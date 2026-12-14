@echo off
setlocal DisableDelayedExpansion
echo Martha %MARTHA_VERSION%
call "%MARTHA_TARGET%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
set "PERLLIB="
set "PERL_LOCAL_LIB_ROOT="
set "PERL_CPANM_OPT="
"%MARTHA_TARGET%\perl\bin\perl.exe" "%~dp0install-martha.pl" "%MARTHA_TARGET%" "%MARTHA_ARCHIVE%" "%MARTHA_VERSION%"
exit /b %ERRORLEVEL%
