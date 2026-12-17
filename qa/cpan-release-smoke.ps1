[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Tarball, [string]$NHCSource, [string]$Setup)
$ErrorActionPreference = 'Stop'
$env:MARTHA_TEST_TARBALL = (Resolve-Path -LiteralPath $Tarball).Path
$archiveName = Split-Path -Leaf $env:MARTHA_TEST_TARBALL
if ($archiveName -notmatch '^App-Martha-([0-9._]+)\.tar\.gz$') { throw "Unexpected distribution filename: $archiveName" }
$env:MARTHA_TEST_VERSION = $Matches[1]
$env:MARTHA_CHECKOUT = (Resolve-Path .).Path
$work = Join-Path $env:RUNNER_TEMP ('Martha CPAN ' + [guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -ItemType Directory -Path $work -Force | Out-Null
$base = 'https://github.com/oodler577/Perl-Dist-Strawberry/releases/download/community-wx-5.42.3.1-2/'
$trees = @(
    @{ Name = 'Regular Strawberry'; Zip = 'strawberry-perl-5.42.3.1-64bit-wx-3.011-portable.zip'; Hash = 'e6110363cf68f28e55271c744035c6a883dce487df59d7fb9544ad6e98752f05' },
    @{ Name = 'PDL Strawberry'; Zip = 'strawberry-perl-5.42.3.1-64bit-wx-3.011-pdl-portable.zip'; Hash = '0354267746ffed1e2aa5ec338f12223c48bd9f85afd6da322e6179c09e380abe' }
)
@'
@echo off
setlocal DisableDelayedExpansion
call "%~1\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
set "PERL=%~1\perl\bin\perl.exe"
set "MARTHA=%~1\perl\site\bin\martha"
"%PERL%" -S cpanm --verbose "%MARTHA_TEST_TARBALL%" > "%~1\cpanm-install.log" 2>&1 || exit /b 1
"%PERL%" -MApp::Martha -MWx -MPAR::Packer -MWx::Perl::Packager -MApp::PP::Autolink -e "die unless $App::Martha::VERSION eq $ENV{MARTHA_TEST_VERSION}" >> "%~1\cpanm-install.log" 2>&1 || exit /b 1
"%PERL%" -c "%MARTHA%" >> "%~1\cpanm-install.log" 2>&1
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\install.cmd" -Encoding Ascii
foreach ($tree in $trees) { $tree.Root = Join-Path $work $tree.Name }
$trees | ForEach-Object -ThrottleLimit 2 -Parallel {
    $ErrorActionPreference = 'Stop'
    $tree = $_
    $work = $using:work
    $base = $using:base
    $zip = Join-Path $work $tree.Zip
    & curl.exe --fail --silent --show-error --location --retry 3 -o $zip ($base + $tree.Zip)
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash -ne $tree.Hash) {
        throw "Download or hash check failed for $($tree.Zip)"
    }
    New-Item -ItemType Directory -Path $tree.Root -Force | Out-Null
    & tar.exe -xf $zip -C $tree.Root
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath "$($tree.Root)\portableshell.bat")) {
        throw "Extraction failed for $($tree.Name)"
    }
}
$env:MARTHA_TEST_ROOT = $trees[0].Root
$env:MARTHA_ALT_PERL = Join-Path $trees[1].Root 'perl\bin\perl.exe'
$env:MARTHA_TEST_DIR = $work
@'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_TEST_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
"%MARTHA_TEST_ROOT%\perl\bin\perl.exe" -I"%MARTHA_CHECKOUT%\lib" "%MARTHA_CHECKOUT%\qa\profile-check.pl" "%MARTHA_CHECKOUT%\bin\martha" "%MARTHA_ALT_PERL%" --settings-only
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\check-settings.cmd" -Encoding Ascii
& "$work\check-settings.cmd"
if ($LASTEXITCODE) { throw "Perl profile persistence check failed ($LASTEXITCODE)" }
$trees | ForEach-Object -ThrottleLimit 2 -Parallel {
    $ErrorActionPreference = 'Stop'
    $tree = $_
    $work = $using:work
    & "$work\install.cmd" $tree.Root
    if ($LASTEXITCODE) {
        $log = Join-Path $tree.Root 'cpanm-install.log'
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 100 | Write-Host }
        throw "Fresh cpanm install failed in $($tree.Name)"
    }
    Write-Host "Installed and compiled Martha in $($tree.Name)."
}
@'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_TEST_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
"%MARTHA_TEST_ROOT%\perl\bin\perl.exe" "%MARTHA_CHECKOUT%\qa\branding-check.pl" "%MARTHA_TEST_ROOT%\perl\site\bin\martha"
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\check-branding.cmd" -Encoding Ascii
$failures = [System.Collections.Generic.List[string]]::new()
& "$work\check-branding.cmd"
if ($LASTEXITCODE) { $failures.Add("Native branding controls/ICO conversion failed ($LASTEXITCODE)") }
@'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_TEST_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
"%MARTHA_TEST_ROOT%\perl\bin\perl.exe" "%MARTHA_CHECKOUT%\xt\run-applications.pl" --gui
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\check-xt.cmd" -Encoding Ascii
if (Test-Path "$env:MARTHA_CHECKOUT\xt\run-applications.pl") {
    & "$work\check-xt.cmd"
    if ($LASTEXITCODE) { $failures.Add("Extended source application smoke failed ($LASTEXITCODE)") }
}
@'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_TEST_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
"%MARTHA_TEST_ROOT%\perl\bin\perl.exe" "%MARTHA_CHECKOUT%\xt\cli-build.pl" "%MARTHA_TEST_ROOT%\perl\site\bin\martha"
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\check-cli.cmd" -Encoding Ascii
if (Test-Path "$env:MARTHA_CHECKOUT\xt\cli-build.pl") {
    & "$work\check-cli.cmd"
    if ($LASTEXITCODE) { $failures.Add("Native CLI packaging failed ($LASTEXITCODE)") }
}
if ($NHCSource) {
    $env:MARTHA_NHC_SOURCE = (Resolve-Path -LiteralPath $NHCSource).Path
    $env:MARTHA_NHC_PERL_ROOT = $trees[1].Root
    @'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_NHC_PERL_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
set "PERL=%MARTHA_NHC_PERL_ROOT%\perl\bin\perl.exe"
"%PERL%" -MPDL::NetCDF -MUtil::H2O::More -e 1 2>NUL
if errorlevel 1 (
    "%PERL%" -S cpanm --notest PDL::NetCDF Util::H2O::More
    if errorlevel 1 exit /b 1
)
"%PERL%" "%MARTHA_CHECKOUT%\qa\nhc-short-path-check.pl" "%MARTHA_NHC_PERL_ROOT%\perl\site\bin\martha" "%MARTHA_NHC_SOURCE%"
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\check-nhc.cmd" -Encoding Ascii
    & "$work\check-nhc.cmd"
    if ($LASTEXITCODE) { $failures.Add("NHC Explorer 8.3 path check failed ($LASTEXITCODE)") }
}
@'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_TEST_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
set "PERL=%MARTHA_TEST_ROOT%\perl\bin\perl.exe"
set "MARTHA=%MARTHA_TEST_ROOT%\perl\site\bin\martha"
set "FAILED=0"
call :check source-import-check.pl --folder-only
call :check stop-dependency-build.pl "%MARTHA_TEST_DIR%" --selection-only
call :check publisher-check.pl
call :check accent-check.pl
call :check project-workflow-check.pl
call :check quick-package-native-check.pl
call :check installer-overwrite-check.pl
call :check profile-check.pl "%MARTHA_ALT_PERL%"
call :check source-import-check.pl
call :check export-handoff-check.pl "%MARTHA_CHECKOUT%\share\export-example"
call :check stop-dependency-build.pl "%MARTHA_TEST_DIR%"
exit /b %FAILED%

:check
echo [native check] %*
"%PERL%" "%MARTHA_CHECKOUT%\qa\%~1" "%MARTHA%" %2 %3
set "RC=%ERRORLEVEL%"
echo [native check] %* exit=%RC%
if not "%RC%"=="0" set "FAILED=1"
exit /b 0
'@ | Set-Content -LiteralPath "$work\check.cmd" -Encoding Ascii
& "$work\check.cmd"
if ($LASTEXITCODE) { $failures.Add("Additional native Windows acceptance failed ($LASTEXITCODE)") }
if ($Setup) {
    try {
        # Use a fresh extraction, not either previously installed cpanm tree.
        $setupRoot = Join-Path $work 'Standalone Strawberry'
        New-Item -ItemType Directory -Path $setupRoot -Force | Out-Null
        & tar.exe -xf (Join-Path $work $trees[0].Zip) -C $setupRoot
        if ($LASTEXITCODE -ne 0) { throw 'Standalone environment extraction failed' }
        $setupExe = (Resolve-Path -LiteralPath $Setup).Path
        $setupLog = Join-Path $work 'standalone-setup.log'
        $setupArgs = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /PERLROOT="' + $setupRoot + '" /LOG="' + $setupLog + '"'
        $process = Start-Process -FilePath $setupExe -ArgumentList $setupArgs -PassThru
        if (!$process.WaitForExit(600000)) {
            & taskkill.exe /F /T /PID $process.Id
            throw 'Standalone installer timed out'
        }
        if ($process.ExitCode -ne 0) {
            Get-Content -LiteralPath $setupLog -Tail 80 -ErrorAction SilentlyContinue
            Get-ChildItem "$env:LOCALAPPDATA\Martha\Logs" -Filter '*.log' -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending | Select-Object -First 1 | Get-Content -Tail 80
            throw "Standalone installer exit=$($process.ExitCode)"
        }
        $launcher = Join-Path $env:LOCALAPPDATA 'Programs\Martha\launch-martha.cmd'
        $shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Martha\Martha.lnk'
        if (!(Test-Path -LiteralPath $launcher) -or !(Test-Path -LiteralPath $shortcut)) {
            throw 'Standalone installer did not create launcher and Start Menu shortcut'
        }
        $env:MARTHA_SETUP_CHECK_ROOT = $setupRoot
        @'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_SETUP_CHECK_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
"%MARTHA_SETUP_CHECK_ROOT%\perl\bin\perl.exe" -MApp::Martha -MWx -e "die unless $App::Martha::VERSION eq $ENV{MARTHA_TEST_VERSION}" || exit /b 1
"%MARTHA_SETUP_CHECK_ROOT%\perl\bin\perl.exe" -c "%MARTHA_SETUP_CHECK_ROOT%\perl\site\bin\martha"
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\check-setup.cmd" -Encoding Ascii
        & "$work\check-setup.cmd"
        if ($LASTEXITCODE) { throw 'Standalone-installed Perl module/script validation failed' }
        $launched = $null
        try {
            Start-Process -FilePath $shortcut
            $deadline = (Get-Date).AddSeconds(45)
            $expected = Join-Path $setupRoot 'perl\bin\perl.exe'
            do {
                # Restrict to the test's own installed Perl.
                $launched = Get-Process -Name perl -ErrorAction SilentlyContinue | Where-Object {
                    $_.Path -eq $expected -and $_.MainWindowTitle -match 'Martha'
                } | Select-Object -First 1
                if (!$launched) { Start-Sleep -Milliseconds 400 }
            } until ($launched -or (Get-Date) -gt $deadline)
            if (!$launched) { throw 'Start Menu shortcut did not open the Martha window' }
            if (!$launched.CloseMainWindow() -or !$launched.WaitForExit(15000)) { throw 'Martha did not close normally' }
        } finally {
            if ($launched -and !$launched.HasExited) { Stop-Process -Id $launched.Id -Force }
        }
        $uninstaller = Join-Path (Split-Path $launcher) 'unins000.exe'
        $process = Start-Process -FilePath $uninstaller -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru
        if ($process.ExitCode -ne 0 -or (Test-Path -LiteralPath $shortcut) -or (Test-Path -LiteralPath $launcher)) {
            throw 'Standalone uninstall did not remove shortcut and launcher'
        }
        & "$work\check-setup.cmd"
        if ($LASTEXITCODE) { throw 'Standalone uninstall damaged the selected Perl environment' }
        Write-Host 'Standalone installer: fresh environment installed, Start Menu launch, normal close, uninstall and preserved Perl verified.'
    } catch { $failures.Add("Standalone setup qualification: $_") }
}
# Wx::Demo is a distinct compatibility probe, not a substitute for the
# conference release gate. Preserve its real failure and logs separately.
@'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_TEST_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
pwsh -NoProfile -File "%MARTHA_CHECKOUT%\qa\wx-demo-check.ps1" -Perl "%MARTHA_TEST_ROOT%\perl\bin\perl.exe" -Martha "%MARTHA_TEST_ROOT%\perl\site\bin\martha" -Work "%MARTHA_TEST_DIR%"
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\check-demo.cmd" -Encoding Ascii
& "$work\check-demo.cmd"
$demoExit = $LASTEXITCODE
Write-Host "[compatibility probe] upstream Wx::Demo exit=$demoExit (not a release gate)"
if ($env:GITHUB_STEP_SUMMARY) {
    Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Value "### Upstream Wx::Demo compatibility probe: exit $demoExit. See native logs; nonzero means unqualified."
}
if ($failures.Count) { throw ($failures -join "; ") }
# Do not propagate the exploratory subprocess exit code through the GitHub
# PowerShell wrapper. Any release-gate failure above still throws.
exit 0
