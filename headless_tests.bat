@echo off
rem Headless checks: import, main scene, rogue scene and every tests/*_smoke.gd.
rem Double-click to run. Results go to tmp\headless\summary.txt (one line per step)
rem and tmp\headless\<step>.log (full Godot output). tmp\ is ignored by git.
rem Godot is looked up in GODOT_BIN, next to the repo, and in Desktop\Godot_v4.7.2-stable_win64.exe\.
setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0"
set "ROOT=%CD%"
set "LOGDIR=%ROOT%\tmp\headless"
if not exist "%LOGDIR%" mkdir "%LOGDIR%"
del /q "%LOGDIR%\*.log" 2>nul
set "SUMMARY=%LOGDIR%\summary.txt"
set "FAILS=0"

set "GODOT="
if defined GODOT_BIN if exist "%GODOT_BIN%" set "GODOT=%GODOT_BIN%"
for %%P in (
  "%ROOT%\..\Godot_v4.7.2-stable_win64_console.exe"
  "%ROOT%\..\..\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
  "%USERPROFILE%\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
  "%ROOT%\..\..\Godot_v4.7.2-stable_win64_console.exe"
  "%USERPROFILE%\Desktop\Godot_v4.7.2-stable_win64_console.exe"
  "%ROOT%\..\..\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
  "%USERPROFILE%\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
) do (
  if not defined GODOT if exist "%%~fP" if not exist "%%~fP\" set "GODOT=%%~fP"
)
if not defined GODOT (
  for /f "delims=" %%G in ('where godot 2^>nul') do if not defined GODOT set "GODOT=%%G"
)

echo RUNNING %date% %time% > "%SUMMARY%"
if not defined GODOT (
  echo FAIL  godot_not_found  set GODOT_BIN to the Godot 4.7.2 console exe >> "%SUMMARY%"
  echo DONE failed=1 >> "%SUMMARY%"
  echo Godot not found. See %SUMMARY%
  timeout /t 5 >nul
  exit /b 1
)
echo godot=%GODOT% >> "%SUMMARY%"

call :step import "--headless --path godot --editor --import"
call :step main_scene "--headless --path godot --fixed-fps 60 --quit-after 240"
call :step rogue_scene "--headless --path godot --fixed-fps 60 --quit-after 240 res://scenes/rogue_demo.tscn"
for %%T in (combat loot pigment weapon experiment guard_break enemy_behavior enemy_animation rogue_hud rogue_boss rogue_core rogue_endless rogue_upgrade) do (
  call :step %%T_smoke "--headless --path godot --fixed-fps 60 --script res://tests/%%T_smoke.gd"
)

echo DONE failed=!FAILS! %date% %time% >> "%SUMMARY%"
echo.
type "%SUMMARY%"
timeout /t 5 >nul
exit /b !FAILS!

:step
set "NAME=%~1"
set "LOG=%LOGDIR%\%NAME%.log"
echo [%NAME%] ...
"%GODOT%" %~2 > "%LOG%" 2>&1
set "CODE=!ERRORLEVEL!"
set "STATUS=PASS"
findstr /C:"SCRIPT ERROR" /C:"FAILED:" /C:"Parse Error" "%LOG%" >nul 2>&1 && set "STATUS=FAIL"
if not "!CODE!"=="0" set "STATUS=FAIL"
if "!STATUS!"=="FAIL" set /a FAILS+=1
set "LAST="
for /f "usebackq delims=" %%L in (`findstr /R /C:"checks:" /C:"passed" /C:"failed" "%LOG%" 2^>nul`) do set "LAST=%%L"
echo !STATUS!  %NAME%  exit=!CODE!  !LAST! >> "%SUMMARY%"
exit /b 0
