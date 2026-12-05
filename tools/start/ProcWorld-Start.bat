@echo off
rem T252 Stufe 2: Starter. Ersetzt ProcWorld.exe nur, wenn ProcWorld.exe.new da ist UND die SHA-256 zu ProcWorld.exe.new.sha256 passt.
rem T253: ProcWorld-OpenGL.bat.new und ProcWorld-Start.bat.new (aus dem geprueften Update-ZIP) werden mit ersetzt - nur wenn ALLE
rem vorhandenen .new-Dateien ihre Pruefsumme haben, sonst keine. Die alte exe bleibt als ProcWorld.exe.bak. Spielstaende bleiben unberuehrt.
setlocal enabledelayedexpansion
cd /d "%~dp0"
set "BIN=ProcWorld.exe"
set "SELF=ProcWorld-Start.bat"
set "GL=ProcWorld-OpenGL.bat"
if not exist "%BIN%.new" goto run
set "BAD="
call :check "%BIN%"
if exist "%GL%.new" call :check "%GL%"
if exist "%SELF%.new" call :check "%SELF%"
if defined BAD (
  echo Update NICHT eingespielt: Pruefsumme stimmt nicht ^(!BAD!.new^). Die .new-Dateien bleiben liegen.
  pause
  goto run
)
if exist "%BIN%.bak" del /q "%BIN%.bak"
move /y "%BIN%" "%BIN%.bak" >nul
move /y "%BIN%.new" "%BIN%" >nul
del /q "%BIN%.new.sha256" >nul 2>&1
if exist "%GL%.new" (
  move /y "%GL%.new" "%GL%" >nul
  del /q "%GL%.new.sha256" >nul 2>&1
)
echo Update eingespielt - alte Fassung: %BIN%.bak
rem Sich selbst zuletzt ersetzen: cmd liest eine geklammerte Zeile ganz, bevor sie laeuft; nach exit /b wird die Datei nicht weiter gelesen.
if exist "%SELF%.new" (del /q "%SELF%.new.sha256" >nul 2>&1 & move /y "%SELF%.new" "%SELF%" >nul & start "" "%BIN%" %* & exit /b 0)
:run
start "" "%BIN%" %*
exit /b 0

:check
set "WANT="
set "HAVE="
if exist "%~1.new.sha256" set /p WANT=<"%~1.new.sha256"
for /f "skip=1 tokens=*" %%h in ('certutil -hashfile "%~1.new" SHA256') do if not defined HAVE set "HAVE=%%h"
set "HAVE=!HAVE: =!"
set "WANT=!WANT: =!"
if not defined WANT (set "BAD=%~1" & exit /b 0)
if /i not "!HAVE!"=="!WANT!" set "BAD=%~1"
exit /b 0
