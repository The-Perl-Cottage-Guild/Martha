[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Setup,
    [string]$Tarball,
    [switch]$Pdl,
    [string]$ExpectedVersion = "0.005_43"
)
$ErrorActionPreference = 'Stop'
$env:MARTHA_TEST_VERSION = $ExpectedVersion
$setupExe = (Resolve-Path -LiteralPath $Setup).Path
if ($Tarball) { $Tarball = (Resolve-Path -LiteralPath $Tarball).Path }
$work = Join-Path $env:RUNNER_TEMP ('Martha native test ' + [guid]::NewGuid().ToString('N').Substring(0,8))
$root = Join-Path $work 'Strawberry Perl'
New-Item -ItemType Directory -Path $root -Force | Out-Null
$archive = if ($Pdl) { 'strawberry-perl-5.42.3.1-64bit-wx-3.011-pdl-portable.zip' }
    else { 'strawberry-perl-5.42.3.1-64bit-wx-3.011-portable.zip' }
$expectedHash = if ($Pdl) { '0354267746ffed1e2aa5ec338f12223c48bd9f85afd6da322e6179c09e380abe' }
    else { 'e6110363cf68f28e55271c744035c6a883dce487df59d7fb9544ad6e98752f05' }
$url = 'https://github.com/oodler577/Perl-Dist-Strawberry/releases/download/community-wx-5.42.3.1-2/' + $archive
$zip = Join-Path $work $archive
& curl.exe --fail --show-error --silent --location --retry 3 --output $zip $url
if ($LASTEXITCODE -ne 0) { throw "Downloading $archive failed ($LASTEXITCODE)" }
if ((Get-FileHash -Algorithm SHA256 $zip).Hash -ne $expectedHash) { throw 'Portable ZIP SHA-256 mismatch' }
& tar.exe -xf $zip -C $root
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath "$root\portableshell.bat")) { throw "Portable extraction failed in $root" }
$setupLog = Join-Path $work 'setup.log'
if ($Tarball) {
    $env:MARTHA_TEST_TARBALL = $Tarball
    @'
@echo off
setlocal DisableDelayedExpansion
call "%~1\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
"%~1\perl\bin\perl.exe" -S cpanm --verbose "%MARTHA_TEST_TARBALL%"
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\install-archive.cmd" -Encoding Ascii
    & "$work\install-archive.cmd" $root
    if ($LASTEXITCODE -ne 0) { throw "Martha cpanm installation failed ($LASTEXITCODE)" }
} else {
    $arguments = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /PERLROOT="' + $root + '" /LOG="' + $setupLog + '"'
    $installer = Start-Process -Wait -PassThru -FilePath $setupExe -ArgumentList $arguments
    if ($installer.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $setupLog) { Get-Content -LiteralPath $setupLog -Tail 80 }
        Get-ChildItem "$env:LOCALAPPDATA\Martha\Logs" -Filter '*.log' -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1 | Get-Content -Tail 100
        throw "Martha setup exited with $($installer.ExitCode)"
    }
    $shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Martha\Martha.lnk'
    if (!(Test-Path -LiteralPath $shortcut)) { throw "Missing Start Menu shortcut: $shortcut" }
}

# Run the installed scripts through the activated tree, including its DLL search path.
$env:MARTHA_CHECKOUT = (Resolve-Path .).Path
$env:MARTHA_TEST_ROOT = $root
$env:MARTHA_TEST_DIR = $work
@'
use strict;
use warnings;
use App::Martha;
use App::Pvim v0.1.18;
use Wx;
use Cwd qw(abs_path);
use Win32;
sub canonical {
    my $path = Win32::GetLongPathName(abs_path($_[0])) or die "Missing path: $_[0]";
    $path =~ tr!\\!/!;
    return lc $path;
}
my $root = canonical($ENV{MARTHA_TEST_ROOT});
die "Wrong perl: $^X" unless canonical($^X) eq "$root/perl/bin/perl.exe";
die "Wrong Martha: $App::Martha::VERSION" unless $App::Martha::VERSION eq $ENV{MARTHA_TEST_VERSION};
die "Wrong Wx: $Wx::VERSION" unless $Wx::VERSION eq '3.011';
my $loaded = canonical($INC{'App/Martha.pm'});
die "Wrong module: $loaded" unless index($loaded, "$root/perl/site/lib/") == 0;
printf "Verified %s, Wx %s, Martha %s at %s\n", $^X, $Wx::VERSION, $App::Martha::VERSION, $loaded;
'@ | Set-Content -LiteralPath "$work\installed.pl" -Encoding Ascii
# Replace only the blocking event loop for this test. The actual app.pl creates
# and displays its frame, and the real wx event binding must update its label.
@'
package MarthaSmokeClick;
use strict;
use warnings;
use Wx qw(wxEVT_COMMAND_BUTTON_CLICKED);
{
    no warnings 'redefine';
    *Wx::App::MainLoop = sub {
        my ($app) = @_;
        my $frame = $app->GetTopWindow or die 'Missing example window';
        die 'Unexpected initial label' unless $frame->{status}->GetLabel eq 'Ready';
        my $button = $frame->{button};
        my $event = Wx::CommandEvent->new(wxEVT_COMMAND_BUTTON_CLICKED, $button->GetId);
        $event->SetEventObject($button);
        $button->GetEventHandler->ProcessEvent($event);
        die 'Example handler failed' unless $frame->{status}->GetLabel eq 'Button clicked';
        print "Installed example: button changed label from Ready to Button clicked\n";
        $frame->Destroy;
        return 0;
    };
}
1;
'@ | Set-Content -LiteralPath "$work\MarthaSmokeClick.pm" -Encoding Ascii
@'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_TEST_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
set "PERLLIB="
set "PERL5LIB="
set "PERL5OPT="
set "PERL=%MARTHA_TEST_ROOT%\perl\bin\perl.exe"
set "MARTHA=%MARTHA_TEST_ROOT%\perl\site\bin\martha"
"%PERL%" "%MARTHA_TEST_DIR%\installed.pl" || exit /b 1
"%PERL%" -c "%MARTHA%" || exit /b 1
"%PERL%" "%MARTHA%" --signing-helper > "%MARTHA_TEST_DIR%\signing-helper.txt" || exit /b 1
"%PERL%" "%MARTHA_CHECKOUT%\qa\publisher-check.pl" "%MARTHA%" || exit /b 1
"%PERL%" "%MARTHA_CHECKOUT%\qa\installer-overwrite-check.pl" "%MARTHA%" || exit /b 1
"%PERL%" "%MARTHA_CHECKOUT%\qa\optional-tools-check.pl" "%MARTHA%" "%MARTHA_TEST_DIR%" || exit /b 1
"%PERL%" -MPAR::Packer -MApp::PP::Autolink -MWx::Perl::Packager -e "exit 0" || exit /b 1
"%PERL%" "%MARTHA_CHECKOUT%\qa\source-import-check.pl" "%MARTHA%" || exit /b 1
"%PERL%" "%MARTHA_CHECKOUT%\qa\export-handoff-check.pl" "%MARTHA%" "%MARTHA_CHECKOUT%\share\export-example" || exit /b 1
"%PERL%" "%MARTHA%" --example "%MARTHA_TEST_DIR%\Example project" || exit /b 1
for %%F in (app.pl DemoFrame.pm demo.wxg) do if not exist "%MARTHA_TEST_DIR%\Example project\%%F" exit /b 1
"%PERL%" "-I%MARTHA_TEST_DIR%" -MMarthaSmokeClick "%MARTHA_TEST_DIR%\Example project\app.pl"
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\smoke.cmd" -Encoding Ascii
& "$work\smoke.cmd"
if ($LASTEXITCODE -ne 0) { throw "Installed example smoke failed ($LASTEXITCODE)" }
$helper = (Get-Content -LiteralPath "$work/signing-helper.txt" -Raw).Trim()
if ((Get-FileHash -LiteralPath $helper).Hash -ne '02c1b78b61c7532a95fa42bed4b7d6e70d90560cf13cc5abc92ec32666e4164b') {
    throw 'The installed signing helper differs from the qualified source'
}
if ($Tarball) { Write-Host 'Passed cpanm installation and native wxPerl example checks.' }
else { Write-Host "Passed native installer and wxPerl example checks. Inno log: $setupLog" }

# Move the entire environment before invoking the installed UI and compiler.
$relocated = Join-Path $work 'Moved Martha With Spaces'
Move-Item -LiteralPath $root -Destination $relocated
$siteDir = Join-Path $relocated 'perl/site/lib'
$bundles = @(Get-ChildItem -LiteralPath $siteDir -Directory -Filter 'inno-setup' -Recurse)
if ($bundles.Count -ne 1) { throw "Expected one installed compiler bundle, found $($bundles.Count)" }
$bundleDir = $bundles[0].FullName
$metadata = Get-Content -LiteralPath "$bundleDir/bundle.json" -Raw | ConvertFrom-Json
if ($metadata.version -ne '6.5.4') { throw "Unexpected bundle version $($metadata.version)" }
foreach ($entry in $metadata.sha256.PSObject.Properties) {
    $path = Join-Path $bundleDir $entry.Name
    if ((Get-FileHash -LiteralPath $path).Hash -ne $entry.Value) { throw "Bundle digest mismatch for $($entry.Name)" }
}
$expectedLicense = 'a7f97b166be34fc8bf04e79617b9f56b2aa7903a2808f94155e449c80bdfdcc2'
if ((Get-FileHash -LiteralPath "$bundleDir/LICENSE.TXT").Hash -ne $expectedLicense) {
    throw 'The bundled license differs from the upstream 6.5.4 license'
}
$external = Join-Path $work 'External Compiler'
Copy-Item -LiteralPath $bundleDir -Destination $external -Recurse
$env:MARTHA_TEST_ROOT = $relocated
$env:MARTHA_TEST_OVERRIDE = Join-Path $external 'ISCC.exe'
@'
@echo off
setlocal DisableDelayedExpansion
call "%MARTHA_TEST_ROOT%\portableshell.bat" /SETENV
if errorlevel 1 exit /b 1
set "PERLLIB="
set "PERL5LIB="
set "PERL5OPT="
set "PERL=%MARTHA_TEST_ROOT%\perl\bin\perl.exe"
set "MARTHA=%MARTHA_TEST_ROOT%\perl\site\bin\martha"
"%PERL%" "%MARTHA_CHECKOUT%\qa\inno-bundle-check.pl" "%MARTHA%" "%MARTHA_TEST_OVERRIDE%" "%MARTHA_TEST_ROOT%" || exit /b 1
"%PERL%" "%MARTHA_CHECKOUT%\qa\stop-dependency-build.pl" "%MARTHA%" "%MARTHA_TEST_DIR%"
exit /b %ERRORLEVEL%
'@ | Set-Content -LiteralPath "$work\offline.cmd" -Encoding Ascii

# Block outbound network access for the relocated Perl and both compiler trees.
$programs = @("$relocated\perl\bin\perl.exe")
$programs += @(Get-ChildItem -LiteralPath $bundleDir,$external -Filter '*.exe' | ForEach-Object FullName)
$group = 'Martha offline acceptance ' + [guid]::NewGuid().ToString('N')
try {
    foreach ($program in $programs) {
        New-NetFirewallRule -DisplayName "Martha offline $program" -Group $group -Direction Outbound -Action Block -Program $program -Profile Any | Out-Null
    }
    & "$work\offline.cmd"
    if ($LASTEXITCODE -ne 0) { throw "Relocated offline acceptance failed ($LASTEXITCODE)" }
} finally {
    Remove-NetFirewallRule -Group $group -ErrorAction SilentlyContinue
}
Write-Host 'Verified the Help license dialog and compiler selection after relocation with outbound networking blocked.'

foreach ($file in Get-ChildItem -LiteralPath $work -Filter 'child-*.pid') {
    $pidValue = [int](Get-Content -LiteralPath $file.FullName)
    if (Get-Process -Id $pidValue -ErrorAction SilentlyContinue) { throw "Fixture child is still running ($pidValue)" }
}
Write-Host 'Verified both cancellation controls against the installed application.'
