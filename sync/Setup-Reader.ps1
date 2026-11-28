param([switch]$NoLaunch)
$ErrorActionPreference = 'Stop'
$vault = Split-Path -Parent $PSScriptRoot
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) { throw 'Install Git for Windows from https://git-scm.com/download/win and run this file again.' }
if (-not (Test-Path -LiteralPath (Join-Path $vault '.git'))) {
    throw 'This must be a git clone, not a downloaded ZIP. Follow README.md: git clone https://github.com/ShinozakiAichi/kniga-mira.git'
}
$lock = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'plugins.lock.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($plugin in $lock) {
    if ($plugin.id -notmatch '^[a-z0-9-]+$') { throw 'Invalid plugin id' }
    $dir = Join-Path $vault ('.obsidian/plugins/' + $plugin.id)
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    foreach ($asset in $plugin.assets) {
        if ($asset.name -notin @('main.js', 'manifest.json', 'styles.css')) { throw 'Unexpected asset' }
        if (-not $asset.url.StartsWith('https://github.com/')) { throw 'Unexpected download host' }
        $target = Join-Path $dir $asset.name
        if ((Test-Path -LiteralPath $target) -and ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ieq $asset.sha256)) { continue }
        $temp = $target + '.download'
        Invoke-WebRequest -UseBasicParsing -Uri $asset.url -OutFile $temp
        if ((Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash -ine $asset.sha256) { throw "Checksum mismatch: $($plugin.id)/$($asset.name)" }
        Move-Item -LiteralPath $temp -Destination $target -Force
    }
    Write-Host "Installed $($plugin.id) $($plugin.version)"
}
$settings = @{
    autoSaveInterval = 0; autoPushInterval = 0; autoPullInterval = 5
    autoPullOnBoot = $true; disablePush = $true; pullBeforePush = $true
    syncMethod = 'rebase'; rebaseAutoStash = 'enabled'
    differentIntervalCommitAndPush = $true
    disablePopups = $true; disablePopupsForNoChanges = $true
    showErrorNotices = $true; showStatusBar = $true
}
$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $vault '.obsidian/plugins/obsidian-git/data.json'), ($settings | ConvertTo-Json), $utf8)
& git -C $vault config pull.rebase true
if ($LASTEXITCODE -ne 0) { throw 'Could not configure Git' }
& git -C $vault config rebase.autoStash true
& git -C $vault config core.longpaths true
Write-Host 'Ready. Open this folder as an Obsidian vault and enable its community plugins. Updates run while Obsidian is open.'
if (-not $NoLaunch) {
    $entry = Join-Path $vault '00 Навигация/Начать здесь.md'
    Start-Process ('obsidian://open?path=' + [uri]::EscapeDataString($entry))
}
