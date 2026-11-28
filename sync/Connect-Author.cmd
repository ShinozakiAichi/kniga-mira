@echo off
setlocal
where git >nul 2>nul
if errorlevel 1 (
  echo Install Git for Windows from https://git-scm.com/download/win then run this file again.
  pause
  exit /b 1
)
set "bookTarget=%~dp0KnigaMira-Sync"
if exist "%bookTarget%" (
  echo Folder already exists: %bookTarget%
  echo Open its sync folder and run Setup-Editor.cmd. Existing files were not changed.
  pause
  exit /b 1
)
git clone https://github.com/ShinozakiAichi/kniga-mira.git "%bookTarget%"
if errorlevel 1 (
  pause
  exit /b 1
)
call "%bookTarget%\sync\Setup-Editor.cmd"
endlocal
