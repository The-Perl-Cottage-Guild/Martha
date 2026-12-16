[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Tarball, [string]$NHCSource)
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
"%PERL%" "%MARTHA_CHECKOUT%\qa\source-import-check.pl" "%MARTHA%" --folder-only || set "FAILED=1"
"%PERL%" "%MARTHA_CHECKOUT%\qa\stop-dependency-build.pl" "%MARTHA%" "%MARTHA_TEST_DIR%" --selection-only || set "FAILED=1"
"%PERL%" "%MARTHA_CHECKOUT%\qa\publisher-check.pl" "%MARTHA%" || set "FAILED=1"
"%PERL%" "%MARTHA_CHECKOUT%\qa\profile-check.pl" "%MARTHA%" "%MARTHA_ALT_PERL%" || set "FAILED=1"
"%PERL%" "%MARTHA_CHECKOUT%\qa\source-import-check.pl" "%MARTHA%" || set "FAILED=1"
"%PERL%" "%MARTHA_CHECKOUT%\qa\export-handoff-check.pl" "%MARTHA%" "%MARTHA_CHECKOUT%\share\export-example" || set "FAILED=1"
"%PERL%" "%MARTHA_CHECKOUT%\qa\stop-dependency-build.pl" "%MARTHA%" "%MARTHA_TEST_DIR%"
if errorlevel 1 set "FAILED=1"
exit /b %FAILED%
'@ | Set-Content -LiteralPath "$work\check.cmd" -Encoding Ascii
& "$work\check.cmd"
if ($LASTEXITCODE) { $failures.Add("Additional native Windows acceptance failed ($LASTEXITCODE)") }
if ($failures.Count) { throw ($failures -join "; ") }
