@echo off
rem T252 Stufe 2: Starter. Ersetzt ProcWorld.exe nur, wenn ProcWorld.exe.new da ist UND die SHA-256 zu ProcWorld.exe.new.sha256 passt.
rem Die alte Datei bleibt als ProcWorld.exe.bak. Spielstaende (user://) bleiben unberuehrt.
setlocal enabledelayedexpansion
cd /d "%~dp0"
set "BIN=ProcWorld.exe"
if exist "%BIN%.new" (
  set "WANT="
  set "HAVE="
  if exist "%BIN%.new.sha256" set /p WANT=<"%BIN%.new.sha256"
  for /f "skip=1 tokens=*" %%h in ('certutil -hashfile "%BIN%.new" SHA256') do if not defined HAVE set "HAVE=%%h"
  set "HAVE=!HAVE: =!"
  set "WANT=!WANT: =!"
  if defined WANT if /i "!HAVE!"=="!WANT!" (
    if exist "%BIN%.bak" del /q "%BIN%.bak"
    move /y "%BIN%" "%BIN%.bak" >nul
    move /y "%BIN%.new" "%BIN%" >nul
    del /q "%BIN%.new.sha256" >nul 2>&1
    echo Update eingespielt - alte Fassung: %BIN%.bak
  ) else (
    echo Update NICHT eingespielt: Pruefsumme stimmt nicht. %BIN%.new bleibt liegen.
    pause
  )
)
start "" "%BIN%" %*
