[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Perl, [Parameter(Mandatory=$true)][string]$Martha, [Parameter(Mandatory=$true)][string]$Work)
# Run inside the activated Strawberry tree. The upstream source is never
# modified. Explicit resource inclusion mirrors the normal GUI Resources action.
$ErrorActionPreference = 'Stop'
$demo = Join-Path $Work 'Wx Demo upstream'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\xt\applications\Wx-Demo-0.22') -Destination $demo -Recurse
$source = Join-Path $demo 'bin\wxperl_demo.pl'
function Run-Checked([string]$Name,[string]$Program,[string]$Arguments,[string]$Cwd,[int]$Seconds=90) {
    $out = Join-Path $Work "$Name.stdout.txt"
    $err = Join-Path $Work "$Name.stderr.txt"
    $p = Start-Process -FilePath $Program -ArgumentList $Arguments -WorkingDirectory $Cwd -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
    if (!$p.WaitForExit($Seconds * 1000)) {
        & taskkill.exe /F /T /PID $p.Id
        throw "$Name timed out (see stdout and stderr)"
    }
    if ($p.ExitCode -ne 0) {
        Get-Content -LiteralPath $out -Tail 35 | Write-Host
        Get-Content -LiteralPath $err -Tail 35 | Write-Host
        throw "$Name exited $($p.ExitCode)"
    }
    return $out
}
# Install only the prerequisites declared by the upstream distribution.
$deps = Run-Checked 'demo-prereqs' $Perl '-S cpanm Class::Accessor::Fast UNIVERSAL::require File::Slurp File::chdir Module::Pluggable IO::Scalar' $demo 450
$baseline = Run-Checked 'demo-source-list' $Perl "-Ilib ""$source"" --list" $demo
$reference = @(Get-Content -LiteralPath $baseline | Where-Object { $_.Trim() -ne '' })
if ($reference.Count -lt 20 -or $reference -notcontains 'wxButton') { throw 'Upstream source list did not contain a substantive set of demos' }
Write-Host "Wx::Demo actual source inventory: $($reference.Count) entries"
# Console packaging is needed to compare --list stdout in the same way.
# The complete local plugin tree is an explicit Resources selection because
# the upstream app searches the filesystem and reads its own Perl sources.
# Force Include names are resolved against the selected Perl's actual files.
$options = Run-Checked 'demo-module-options' $Perl ('"' + (Join-Path $PSScriptRoot 'demo-module-options.pl') + '" "' + $demo + '"') $demo
$forced = @(Get-Content -LiteralPath $options -Raw | ConvertFrom-Json)
if (!$forced.Count) { throw 'No real module options discovered for the plugin tree' }
Write-Host "Wx::Demo explicit module options: $($forced -join ', ')"
$project = Join-Path $demo 'wxperl_demo.wxp'
@{
    format='wxperl-helper-project'; version=8; source_root='.'; perl_script_path='bin/wxperl_demo.pl';
    build_mode='console'; makefile_fields=@{dist='dist-console';release='release-console';exe='wxperl_demo.exe'};
    resources=@('lib/Wx'); force_modules=$forced; iss_fields=@{app_name='wxPerl demo';app_version='0.22.0';launch_after=1;launch_checked=1;install_scope=0}
} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $project -Encoding utf8NoBOM
$build = Run-Checked 'demo-build' $Perl """$Martha"" build ""$project"" --zip --verbose" $demo 900
$last = Get-Content -LiteralPath $build | Where-Object { $_ -match '^\{.*"project"' } | Select-Object -Last 1
if (!$last) { throw 'Batch build returned no artifact summary' }
$art = $last | ConvertFrom-Json
if (!(Test-Path -LiteralPath $art.exe) -or !(Test-Path -LiteralPath $art.zip) -or !(Test-Path -LiteralPath $art.installer)) {
    throw 'Batch demo artifacts are missing'
}
$relocated = Join-Path $Work 'Demo relocated'
Expand-Archive -LiteralPath $art.zip -DestinationPath $relocated
$copy = Join-Path $relocated 'wxperl_demo.exe'
if ((Get-FileHash -LiteralPath $copy).Hash -ne (Get-FileHash -LiteralPath $art.exe).Hash) { throw 'Portable demo payload changed' }
function Assert-Inventory([string]$Stage,[string]$Exe,[string]$Cwd) {
    $out = Run-Checked $Stage $Exe '--list' $Cwd
    $actual = @(Get-Content -LiteralPath $out | Where-Object { $_.Trim() -ne '' })
    $difference = @(Compare-Object -ReferenceObject ($reference | Sort-Object) -DifferenceObject ($actual | Sort-Object))
    if ($difference.Count) {
        $difference | Format-Table | Out-String | Write-Host
        throw "$Stage plugin inventory mismatch: source $($reference.Count), packaged $($actual.Count)"
    }
    Write-Host "$Stage inventory equals source ($($actual.Count) entries)"
}
$oldPath = $env:PATH
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    foreach ($name in 'PERL5LIB','PERLLIB','PERL5OPT','PERL_LOCAL_LIB_ROOT') {
        Remove-Item "Env:$name" -ErrorAction SilentlyContinue
    }
    Assert-Inventory 'demo-portable-list' $copy $relocated
    $installed = Join-Path $Work 'Demo installed'
    $null = Run-Checked 'demo-install' $art.installer "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=""$installed""" $relocated 120
    try {
        Assert-Inventory 'demo-installed-list' (Join-Path $installed 'wxperl_demo.exe') $installed
        # PAR can put its top-level window in a child process. Require the
        # actual named window from this launch. Capture startup diagnostics.
        foreach ($widget in 'wxButton','wxArtProvider') {
            if ($reference -notcontains $widget) { throw "Missing upstream $widget" }
            $out = Join-Path $Work "demo-widget-$widget.stdout.txt"
            $err = Join-Path $Work "demo-widget-$widget.stderr.txt"
            $p = Start-Process -FilePath (Join-Path $installed 'wxperl_demo.exe') -ArgumentList "--show $widget" -WorkingDirectory $installed -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
            $window = $null
            try {
                $deadline = (Get-Date).AddSeconds(45)
                do {
                    Start-Sleep -Milliseconds 250
                    $p.Refresh()
                    $ids = @([int]$p.Id)
                    $processes = @(Get-CimInstance Win32_Process)
                    do {
                        $previous = $ids.Count
                        $ids += @($processes | Where-Object { $ids -contains [int]$_.ParentProcessId -and $ids -notcontains [int]$_.ProcessId } | ForEach-Object { [int]$_.ProcessId })
                    } while ($ids.Count -gt $previous)
                    $window = Get-Process -Id $ids -ErrorAction SilentlyContinue |
                        Where-Object { $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -match 'wxPerl demo' } |
                        Select-Object -First 1
                } until ($window -or $p.HasExited -or (Get-Date) -gt $deadline)
                if (!$window) {
                    Get-Content -LiteralPath $out -Tail 35 | Write-Host
                    Get-Content -LiteralPath $err -Tail 35 | Write-Host
                    throw "Installed demo $widget did not open its named main window (launcher exit: $($p.ExitCode))"
                }
                Start-Sleep -Seconds 2
                $window.Refresh()
                if ($window.HasExited -or !$window.CloseMainWindow() -or !$window.WaitForExit(15000) -or $window.ExitCode) { throw "Installed demo $widget did not close normally" }
                if (!$p.WaitForExit(15000) -or $p.ExitCode) { throw "Installed demo $widget launcher did not exit normally" }
                Write-Host "Installed demo $widget opened and closed normally"
            } finally {
                if (!$p.HasExited) { & taskkill.exe /F /T /PID $p.Id }
            }
        }
    } finally {
        $null = Run-Checked 'demo-uninstall' (Join-Path $installed 'unins000.exe') '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' $relocated 120
        if (Test-Path -LiteralPath (Join-Path $installed 'wxperl_demo.exe')) { throw 'Demo executable retained after uninstall' }
    }
} finally { $env:PATH = $oldPath }
Write-Host 'Wx::Demo native source/packaged plugin inventory, ZIP, installed launch and uninstall passed.'
