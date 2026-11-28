const { Plugin, Notice } = require('obsidian');
const { execFile } = require('child_process');
const fs = require('fs');
const path = require('path');
const policy = {autoSaveInterval:0.5, autoPushInterval:0, autoPullInterval:0,
  autoPullOnBoot:false, differentIntervalCommitAndPush:false, autoBackupAfterFileChange:false,
  syncMethod:'merge', rebaseAutoStash:'enabled', mergeStrategy:'none', pullBeforePush:true,
  gitTimeout:60, showErrorNotices:true, disablePopupsForNoChanges:true};
function canonical(text) {
  const sort = x => Array.isArray(x) ? x.map(sort) : x && typeof x === 'object'
    ? Object.fromEntries(Object.keys(x).sort().map(k=>[k,sort(x[k])])) : x;
  return JSON.stringify(sort(JSON.parse(text)));
}
module.exports = class BookSync extends Plugin {
  async onload() {
    this.closed=false; this.busy=false; this.warned=new Set(); this.hooks=[];
    this.status=this.addStatusBarItem(); this.status.setText('Синхронизация: настройка…');
    this.addCommand({id:'sync-now',name:'Синхронизировать сейчас',callback:()=>{
      const g=this.app.plugins.plugins['obsidian-git'];
      if(g?.promiseQueue && g?.gitActions) g.promiseQueue.addTask(()=>g.gitActions.commitAndSync({fromAutoBackup:false,mode:'all'}));
    }});
    this.app.workspace.onLayoutReady(()=>this.connect());
    this.registerInterval(window.setInterval(()=>this.connect(),5000));
  }
  git(args) { return new Promise((resolve,reject)=>execFile('git',args,
    {cwd:this.app.vault.adapter.getBasePath(),windowsHide:true,timeout:15000,encoding:'utf8'},
    (e,out,err)=>e?reject(new Error(err || e.message)):resolve(out.trim()))); }
  warn(key,message) {this.status.setText(message); if(!this.warned.has(key)){this.warned.add(key);new Notice(message,15000);} }
  async connect() {
    if(this.closed || this.connecting)return;
    const g=this.app.plugins.plugins['obsidian-git'];
    if(!g?.gitReady || !g.gitActions?.commitAndSync || !g.automaticsManager)return;
    if(this.connected===g){this.checkState();return;}
    this.connecting=true;
    try {
      await this.git(['config','pull.rebase','false']);
      await this.git(['config','merge.autoStash','true']);
      // PowerShell is present on both supported Windows desktops. Other platforms retain normal Git behavior.
      if(process.platform==='win32') {
        await this.git(['config','filter.book-graph.clean','powershell.exe -NoProfile -ExecutionPolicy Bypass -File sync/Normalize-Graph.ps1']);
        await this.git(['config','filter.book-graph.required','true']);
      }
      g.automaticsManager.unload();
      Object.assign(g.settings,policy);
      if(g.settings.disablePush){g.settings.autoSaveInterval=0;g.settings.autoPullInterval=0.5;}
      await g.saveSettings();
      const target=g.gitActions, original=target.commitAndSync, self=this;
      const wrapped=async function(...args){
        if(self.busy)return {status:'skipped',reason:'book-sync-busy'};
        self.busy=true;
        let snapshots=[];
        try {
          if(self.checkState()) return {status:'skipped',reason:'repository-needs-attention'};
          self.status.setText('Синхронизация…');
          await self.validate();
          for(const leaf of self.app.workspace.getLeavesOfType('canvas')) {
            const v=leaf.view;
            if(!v.file || typeof v.getViewData!=='function')continue;
            const before=v.getViewData(); canonical(before);
            if(typeof v.save==='function')await v.save();
            snapshots.push({view:v,file:v.file,before:canonical(v.getViewData())});
          }
          await self.validate();
          const result=await original.apply(this,args);
          if(!self.checkState()) {
            await self.refreshCanvases(snapshots);
            if(result?.status==='error') self.warn('sync-error','Синхронизация: ошибка. Подробности — в уведомлении Git.');
            else self.status.setText('Синхронизация: цикл завершён '+new Date().toLocaleTimeString());
          }
          return result;
        } catch(e){self.warn(String(e.message),'Синхронизация остановлена: '+e.message);throw e;}
        finally {self.busy=false;}
      };
      target.commitAndSync=wrapped;this.hooks.push(()=>{if(target.commitAndSync===wrapped)target.commitAndSync=original;});
      this.connected=g;g.automaticsManager.reload('commit','pull','push');
      this.status.setText('Синхронизация: каждые 30 секунд');this.checkState();
    } catch(e){this.warn('setup','Не удалось настроить синхронизацию: '+e.message);}
    finally {this.connecting=false;}
  }
  checkState() {
    const root=path.join(this.app.vault.adapter.getBasePath(),'.git');
    const blocked=['rebase-merge','rebase-apply','MERGE_HEAD'].some(n=>fs.existsSync(path.join(root,n)));
    if(blocked)this.warn('conflict','Синхронизация: требуется объединить конфликт. Автоотправка приостановлена; версии сохранены в Git.');
    else this.warned.delete('conflict');
    return blocked;
  }
  async validate() {
    for(const file of this.app.vault.getFiles()) {
      if(!['canvas','graph','md'].includes(file.extension))continue;
      const raw=await this.app.vault.read(file);
      if(/^(<<<<<<< .+|>>>>>>> .+)$/m.test(raw))throw new Error('строки конфликта в '+file.path);
      if(['canvas','graph'].includes(file.extension)) {
        let d;try{d=JSON.parse(raw);}catch{throw new Error('повреждён JSON: '+file.path);}
        if(file.extension==='graph' && d.format!=='graphs-plus')throw new Error('неверный формат графа: '+file.path);
        if(file.extension==='canvas' && (!Array.isArray(d.nodes)||!Array.isArray(d.edges)))throw new Error('неверный формат Canvas: '+file.path);
      }
    }
  }
  async refreshCanvases(snapshots) {
    for(const {view,file,before} of snapshots) {
      if(view.file?.path!==file.path)continue;
      const disk=await this.app.vault.read(file);let incoming,current;
      try{incoming=canonical(disk);current=canonical(view.getViewData());}catch{this.warn(file.path,'Canvas не обновлён: некорректный JSON в '+file.path);continue;}
      if(current===incoming)continue;
      if(current===before) {view.setViewData(disk,false);continue;}
      // Never replace changes made in the open editor while a network operation was running.
      const dir='.reader-backups/canvas';
      if(!await this.app.vault.adapter.exists('.reader-backups'))await this.app.vault.adapter.mkdir('.reader-backups');
      if(!await this.app.vault.adapter.exists(dir))await this.app.vault.adapter.mkdir(dir);
      const stem=file.basename.replace(/[<>:"/\\|?*]/g,'_')+'-'+Date.now();
      await this.app.vault.adapter.write(dir+'/'+stem+'-editor.canvas',view.getViewData());
      await this.app.vault.adapter.write(dir+'/'+stem+'-incoming.canvas',disk);
      this.warn(file.path,'Canvas изменялся во время синхронизации. Обе версии сохранены в .reader-backups/canvas; открытая схема не заменена.');
    }
  }
  onunload(){this.closed=true;for(const undo of this.hooks||[])undo();}
};
module.exports.canonical=canonical;
module.exports.policy=policy;
