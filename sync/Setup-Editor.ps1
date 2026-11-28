param([switch]$NoLaunch, [switch]$SkipAuthCheck)
$ErrorActionPreference = 'Stop'
$vault = Split-Path -Parent $PSScriptRoot
# Install verified plugins and start with safe reader settings until authentication succeeds.
& (Join-Path $PSScriptRoot 'Setup-Reader.ps1') -NoLaunch
if (-not $?) { throw 'Plugin installation failed.' }
& git -C $vault config user.name chuahiii
& git -C $vault config user.email '362313976+chuahiii@users.noreply.github.com'
& git -C $vault config credential.helper manager
if ($LASTEXITCODE -ne 0) { throw 'Could not configure Git credentials.' }
if (-not $SkipAuthCheck) {
    Write-Host 'Accept the repository invitation first. Sign in as chuahiii if Git opens a browser.'
    & git -C $vault push --dry-run origin HEAD:main
    if ($LASTEXITCODE -ne 0) { throw 'Write access could not be verified. Accept the invitation, sign in as chuahiii, and run this setup again. Reader mode remains active.' }
}
$settings = @{
    autoSaveInterval = 5; autoPushInterval = 5; autoPullInterval = 5
    autoPullOnBoot = $true; disablePush = $false; pullBeforePush = $true
    syncMethod = 'rebase'; rebaseAutoStash = 'enabled'
    differentIntervalCommitAndPush = $false; autoBackupAfterFileChange = $false
    disablePopups = $true; disablePopupsForNoChanges = $true
    showErrorNotices = $true; showStatusBar = $true
    autoCommitMessage = 'Book update by chuahiii: {{date}}'
}
$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $vault '.obsidian/plugins/obsidian-git/data.json'), ($settings | ConvertTo-Json), $utf8)
Write-Host 'Editor mode ready: save, pull and push every 5 minutes while Obsidian is open.'
if (-not $NoLaunch) {
    $entry = Join-Path $vault '00 Навигация/Начать здесь.md'
    Start-Process ('obsidian://open?path=' + [uri]::EscapeDataString($entry))
}
