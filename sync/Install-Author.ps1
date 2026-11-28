param([string]$ParentFolder = $env:BOOK_SETUP_PARENT, [switch]$LibraryOnly)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$script:BookRemote = 'https://github.com/ShinozakiAichi/kniga-mira.git'
function Find-BookGit {
    $cmd = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($base in @(($env:LOCALAPPDATA + '\Programs'), $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($base -and (Test-Path -LiteralPath "$base\Git\cmd\git.exe")) { return "$base\Git\cmd\git.exe" }
    }
    return $null
}
function Download-BookFile($Url, $Path) { Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Path }
function Get-BookGitRelease {
    $release = Invoke-RestMethod 'https://api.github.com/repos/git-for-windows/git/releases/latest'
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'arm64' } else { '64-bit' }
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'Нужна 64-разрядная Windows.' }
    $asset = @($release.assets | Where-Object { $_.name -match "^Git-[0-9.]+-$arch\.exe$" })
    if ($asset.Count -ne 1 -or $asset[0].digest -notmatch '^sha256:[a-fA-F0-9]{64}$') { throw 'Не удалось определить официальный установщик Git и его контрольную сумму.' }
    return $asset[0]
}
function Install-BookGit($Asset) {
    $work = Join-Path ([IO.Path]::GetTempPath()) ('book-git-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $exe = Join-Path $work $Asset.name
    Write-Host 'Скачиваю официальный установщик Git. Это может занять несколько минут...'
    Download-BookFile $Asset.browser_download_url $exe
    if ((Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash -ine $Asset.digest.Substring(7)) { throw 'Контрольная сумма Git не совпала. Установка остановлена.' }
    if ((Get-AuthenticodeSignature -LiteralPath $exe).Status -ne 'Valid') { throw 'Цифровая подпись Git не подтверждена. Установка остановлена.' }
    Write-Host 'Загрузка проверена. Устанавливаю Git для текущего пользователя...'
    $target = Join-Path $env:LOCALAPPDATA 'Programs\Git'
    $args = @('/VERYSILENT','/NORESTART','/NOCANCEL','/SP-', ('/DIR="' + $target + '"'), '/o:PathOption=Cmd','/o:UseCredentialManager=Enabled', ('/LOG="' + (Join-Path $work 'install.log') + '"'))
    $process = Start-Process -FilePath $exe -ArgumentList $args -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -notin @(0,3010)) { throw "Git не установился. Код: $($process.ExitCode). Журнал: $work\install.log" }
    $env:Path = (Join-Path $target 'cmd') + ';' + $env:Path
}
function Ensure-BookGit {
    Write-Host '[1/5] Проверяю Git...'
    $git = Find-BookGit
    if (-not $git) {
        Write-Host 'Git не найден. Скачаю и установлю его автоматически.'
        Install-BookGit (Get-BookGitRelease)
        $git = Find-BookGit
        if (-not $git) { throw 'После установки Git не найден. Перезагрузите Windows и повторите запуск.' }
    } else { Write-Host 'Git уже установлен. Повторная установка не нужна.' }
    $env:Path = (Split-Path -Parent $git) + ';' + $env:Path
    return $git
}
function Invoke-BookGit($Git, [string[]]$GitArgs, $Failure) {
    $old = $ErrorActionPreference
    try { $ErrorActionPreference = 'Continue'; $output = & $Git @GitArgs 2>&1; $code = $LASTEXITCODE }
    finally { $ErrorActionPreference = $old }
    if ($code -ne 0) { throw "$Failure`nПодробности Git: $($output -join "`n")" }
    return ($output -join "`n")
}
function Login-BookAuthor($Git) {
    Write-Host '[2/5] Вход в GitHub перед настройкой базы.'
    Write-Host 'Войдите как chuahiii. Пароль вводите только в браузере на сайте GitHub.'
    Write-Host 'Примите приглашение: https://github.com/ShinozakiAichi/kniga-mira/invitations'
    Write-Host 'Открываю вход GitHub. Если окно не появилось, проверьте панель задач.'
    $old = $ErrorActionPreference
    try { $ErrorActionPreference = 'Continue'; & $Git credential-manager github login --username chuahiii --browser --force; $code = $LASTEXITCODE }
    finally { $ErrorActionPreference = $old }
    if ($code -ne 0) { throw 'Вход не завершён. Повторите запуск и войдите как chuahiii. Если Credential Manager отсутствует, переустановите Git с включённым Credential Manager.' }
    Write-Host 'Вход завершён. Право отправки проверю отдельно.'
}
function Prepare-BookRepository($Git, $Vault) {
    Write-Host '[3/5] Подключаю базу книги...'
    if (Test-Path -LiteralPath $Vault) {
        if (-not (Test-Path -LiteralPath (Join-Path $Vault '.git'))) { throw "Папка уже существует, но не подключена к Git: $Vault. Она не изменена. Перенесите файл запуска в другую папку." }
        $remote = Invoke-BookGit $Git @('-C',$Vault,'remote','get-url','origin') 'Не удалось проверить адрес базы.'
        if ($remote.Trim() -notmatch '^https://(chuahiii@)?github\.com/ShinozakiAichi/kniga-mira(\.git)?/?$') { throw 'В этой папке другой репозиторий. Изменения не выполнялись.' }
        Write-Host 'Найдена подключённая копия. Локальные записи сохраняются.'
    } else {
        Write-Host 'Скачиваю актуальную базу. Старый архив и старую папку не трогаю.'
        $null = Invoke-BookGit $Git @('clone','--quiet',$script:BookRemote,$Vault) 'Не удалось скачать базу. Проверьте интернет и повторите запуск.'
    }
    foreach ($pair in @(@('user.name','chuahiii'),@('user.email','362313976+chuahiii@users.noreply.github.com'),@('credential.helper','manager'),@('credential.https://github.com.username','chuahiii'),@('pull.rebase','true'),@('rebase.autoStash','true'),@('core.longpaths','true'))) {
        $null = Invoke-BookGit $Git @('-C',$Vault,'config',$pair[0],$pair[1]) 'Не удалось сохранить настройки Git.'
    }
    $null = Invoke-BookGit $Git @('-C',$Vault,'config','--replace-all','credential.https://github.com.helper','') 'Не удалось настроить вход GitHub.'
    $null = Invoke-BookGit $Git @('-C',$Vault,'config','--add','credential.https://github.com.helper','manager') 'Не удалось настроить вход GitHub.'
    $null = Invoke-BookGit $Git @('-C',$Vault,'push','--dry-run','origin','HEAD:main') 'Право записи не подтверждено. Примите приглашение и войдите как chuahiii. Если удалённая база новее локальной, сначала получите обновления через Git: Pull.'
    Write-Host 'Право записи подтверждено. Проверка ничего не отправляла.'
}
function Install-BookPlugins($Vault) {
    Write-Host '[4/5] Устанавливаю и проверяю плагины Obsidian...'
    $lock = Get-Content -LiteralPath (Join-Path $Vault 'sync/plugins.lock.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($plugin in $lock) {
        if ($plugin.id -notmatch '^[a-z0-9-]+$') { throw 'Некорректное имя плагина в списке установки.' }
        $dir = Join-Path $Vault ('.obsidian/plugins/' + $plugin.id)
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        foreach ($asset in $plugin.assets) {
            if ($asset.name -notin @('main.js','manifest.json','styles.css') -or -not $asset.url.StartsWith('https://github.com/')) { throw 'Некорректный адрес файла плагина.' }
            $target = Join-Path $dir $asset.name
            if ((Test-Path -LiteralPath $target) -and ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ieq $asset.sha256)) { continue }
            $temp = $target + '.download'
            Download-BookFile $asset.url $temp
            if ((Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash -ine $asset.sha256) { throw "Ошибка проверки плагина $($plugin.id). Файл не установлен. Повторите запуск." }
            Move-Item -LiteralPath $temp -Destination $target -Force
        }
        Write-Host "  Готово: $($plugin.id), версия $($plugin.version)"
    }
}
function Set-BookEditor($Vault) {
    Write-Host '[5/5] Включаю двустороннюю синхронизацию...'
    $settings = @{autoSaveInterval=5;autoPushInterval=5;autoPullInterval=5;autoPullOnBoot=$true;disablePush=$false;pullBeforePush=$true;syncMethod='rebase';rebaseAutoStash='enabled';differentIntervalCommitAndPush=$false;autoBackupAfterFileChange=$false;disablePopups=$true;disablePopupsForNoChanges=$true;showErrorNotices=$true;showStatusBar=$true;autoCommitMessage='Обновление книги от chuahiii: {{date}}'}
    [IO.File]::WriteAllText((Join-Path $Vault '.obsidian/plugins/obsidian-git/data.json'), ($settings | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
}
function Open-BookVault($Vault) {
    try { Start-Process ('obsidian://open?path=' + [uri]::EscapeDataString((Join-Path $Vault '00 Навигация/Начать здесь.md'))) }
    catch { Write-Host 'Не удалось открыть Obsidian автоматически. Откройте его сами и выберите указанную папку как хранилище.' }
}
function Invoke-AuthorSetup([string]$Vault, [switch]$NoLaunch) {
    Write-Host 'ПОДКЛЮЧЕНИЕ БАЗЫ КНИГИ ДЛЯ CHUAHIII'
    Write-Host 'Старые записи и архивы не удаляются.'
    if (Get-Process -Name Obsidian -ErrorAction SilentlyContinue) { throw 'Сначала полностью закройте Obsidian, затем запустите этот файл снова.' }
    $git = Ensure-BookGit
    Login-BookAuthor $git
    Prepare-BookRepository $git $Vault
    Install-BookPlugins $Vault
    Set-BookEditor $Vault
    Write-Host ''
    Write-Host 'ГОТОВО! База подключена.' -ForegroundColor Green
    Write-Host "Папка для работы: $Vault"
    Write-Host 'Изменения сохраняются, отправляются и получаются каждые 5 минут, пока Obsidian открыт и есть интернет.'
    Write-Host 'В Obsidian откройте эту папку как хранилище и разрешите его плагины, если появится вопрос.'
    Write-Host 'Собственные записи из старой папки нужно перенести отдельно.'
    if (-not $NoLaunch) { Open-BookVault $Vault }
}
if (-not $LibraryOnly) {
    try {
        if (-not $ParentFolder) { throw 'Не определена папка установки. Запускайте файл Подключить-книгу.cmd.' }
        Invoke-AuthorSetup -Vault (Join-Path $ParentFolder 'KnigaMira-Sync')
    } catch {
        Write-Host ''
        Write-Host ('ОШИБКА: ' + $_.Exception.Message) -ForegroundColor Red
        Write-Host 'Сохраните текст или снимок этого окна и отправьте владельцу базы. После устранения причины запуск можно повторить.'
        exit 1
    }
}
