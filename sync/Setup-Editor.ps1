param([switch]$NoLaunch)
$ErrorActionPreference = 'Stop'
try {
    . (Join-Path $PSScriptRoot 'Install-Author.ps1') -LibraryOnly
    Invoke-AuthorSetup -Vault (Split-Path -Parent $PSScriptRoot) -NoLaunch:$NoLaunch
} catch {
    Write-Host ('ОШИБКА: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Сохраните текст или снимок ошибки. После исправления запустите настройку снова.'
    exit 1
}