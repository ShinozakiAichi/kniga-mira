@echo off
chcp 65001 >nul
setlocal
set "BOOK_SETUP_PARENT=%~dp0"
echo Подключение базы книги. Загружаю программу настройки...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; try { $dir=Join-Path ([IO.Path]::GetTempPath()) ('book-setup-'+[guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $dir | Out-Null; $script=Join-Path $dir 'Install-Author.ps1'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/ShinozakiAichi/kniga-mira/main/sync/Install-Author.ps1' -OutFile $script; & $script -ParentFolder $env:BOOK_SETUP_PARENT } catch { Write-Host ('Ошибка загрузки или настройки: '+$_.Exception.Message); exit 1 }"
echo.
set /p "bookClose=Нажмите Enter, чтобы закрыть: "
endlocal
