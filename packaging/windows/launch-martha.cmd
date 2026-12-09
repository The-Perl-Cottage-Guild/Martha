@echo off
setlocal DisableDelayedExpansion
set "MARTHA_ROOT=%~1"
call "%MARTHA_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 goto :failed
set "PERLLIB="
"%MARTHA_ROOT%\perl\bin\perl.exe" "%MARTHA_ROOT%\perl\site\bin\martha"
if not errorlevel 1 exit /b 0
:failed
echo Martha could not start in "%MARTHA_ROOT%".
pause
exit /b 1
