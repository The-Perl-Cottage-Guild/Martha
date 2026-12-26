#!/usr/bin/env perl
# Native Windows, actual installed Martha. No simulated packager or compiler.
use strict;
use warnings;
use Cwd qw(abs_path);
use File::Spec;
use File::Copy qw(copy);
use File::Path qw(make_path);
use File::Temp qw(tempdir);
use FindBin;
use App::Martha::ProjectFormat ();
use App::Martha::Profiles ();
use App::Martha::FileOps ();
use Win32 ();
use Win32::Process ();
use Archive::Zip ();

my $martha=abs_path(shift // die "Usage: perl xt/cli-build.pl INSTALLED_MARTHA\n");
my $root=tempdir('Martha CLI XXXXXXXX', TMPDIR=>1,CLEANUP=>1);
sub run_process {
    my ($cwd,$timeout,$program,@args)=@_;
    my $command=join ' ',map { qq{"$_"} } $program,@args;
    Win32::Process::Create(my $process,$program,$command,1,
        Win32::Process::NORMAL_PRIORITY_CLASS(),$cwd) or die "Could not start $program: $^E";
    unless ($process->Wait($timeout*1000)) {
        $process->Kill(1);
        die "Timeout: $program @args\n";
    }
    $process->GetExitCode(my $exit);
    return $exit;
}
sub qualify_application {
    my ($name,$entry)=@_;
    my $project_dir=File::Spec->catdir($root,"$name project");
    my $clean=File::Spec->catdir($root,"$name independent launch");
    make_path($project_dir,$clean);
    my $source=File::Spec->catfile($project_dir,"$entry.pl");
    copy(File::Spec->catfile($FindBin::Bin,'applications',$name,"$entry.pl"),$source) or die $!;
    my $perl=abs_path($^X);
    die "Source smoke failed" if run_process($project_dir,60,$perl,$source,'--smoke-test');
    die "CLI did not build EXE and installer" if run_process($root,900,$perl,$martha,'build',
        $project_dir,'--app-version','1.2.3','--zip','--verbose');
    my $project=File::Spec->catfile($project_dir,"$entry.wxp");
    my $data=App::Martha::ProjectFormat::parse(App::Martha::FileOps::read_bytes($project));
    my $state=App::Martha::Profiles::decode_project_paths($data,$project);
    my $mode=$state->{mode_artifacts}{release};
    my $exe=File::Spec->catfile($project_dir,'dist',"$entry.exe");
    my $setup=$mode->{iss_last_installer_path};
    my $zip=$mode->{zip_path};
    die "Missing generated artifacts" unless -s $exe && $setup && -s $setup && $zip && -s $zip;
    my $appid=$state->{iss_fields}{appid};
    die "Missing AppId, version or launch defaults" unless $appid && $state->{iss_fields}{app_version} eq '1.2.3'
        && $state->{iss_fields}{launch_after} && $state->{iss_fields}{launch_checked};
    my $check=Archive::Zip->new;
    die "Cannot read ZIP" unless $check->read($zip)==Archive::Zip::AZ_OK();
    my $copy=File::Spec->catfile($clean,"$entry.exe");
    die "Cannot extract ZIP" unless $check->extractMember("$entry.exe",$copy)==Archive::Zip::AZ_OK();
    die "ZIP payload mismatch" unless App::Martha::FileOps::fingerprint($copy) eq App::Martha::FileOps::fingerprint($exe);
    {
        local $ENV{PATH}="$ENV{SystemRoot}\\System32;$ENV{SystemRoot}";
        local @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
        delete @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
        die "Portable app smoke failed" if run_process($clean,90,$copy,'--smoke-test');
        my $installed=File::Spec->catdir($root,"$name installed");
        die "Install failed" if run_process($clean,120,$setup,'/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',"/DIR=$installed");
        die "Installed app smoke failed" if run_process($installed,90,File::Spec->catfile($installed,"$entry.exe"),'--smoke-test');
        die "Uninstall failed" if run_process($clean,120,File::Spec->catfile($installed,'unins000.exe'),'/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART');
    }
    # The same project is reusable, with its existing artifact and unchanged identity.
    my $before=App::Martha::FileOps::fingerprint($exe);
    die "CLI could not reopen its own project" if run_process($root,180,$perl,$martha,'build',$project,'--target','exe','--zip');
    my $again=App::Martha::ProjectFormat::parse(App::Martha::FileOps::read_bytes($project));
    die "AppId or executable changed unexpectedly" unless $again->{iss_fields}{appid} eq $appid
        && App::Martha::FileOps::fingerprint($exe) eq $before;
    my $again_state=App::Martha::Profiles::decode_project_paths($again,$project);
    my $second_zip=$again_state->{mode_artifacts}{release}{zip_path};
    die "Repeat ZIP did not preserve original" unless $second_zip && $second_zip ne $zip && -s $second_zip && -s $zip;
    if ($name eq 'Hello-Desktop') {
        my $id = $again_state->{mode_artifacts}{release}{build}{operation_id};
        my $old_setup = $again_state->{mode_artifacts}{release}{iss_last_installer_path};
        my $exe_time = (stat($exe))[9];
        my $setup_time = (stat($old_setup))[9];
        sleep 2;
        die 'Full rebuild failed' if run_process($root,900,$perl,$martha,'build',$project,'--rebuild','--verbose');
        my $new = App::Martha::ProjectFormat::parse(App::Martha::FileOps::read_bytes($project));
        my $new_state = App::Martha::Profiles::decode_project_paths($new,$project);
        die 'Full rebuild reused old EXE' unless $new_state->{mode_artifacts}{release}{build}{operation_id} ne $id && (stat($exe))[9]>$exe_time;
        die 'Full rebuild reused old installer' unless (stat($old_setup))[9]>$setup_time;
    }
    print "$name: CLI built and reopened a real project, verified ZIP, launched from clean PATH, installed and uninstalled.\n";
}
qualify_application('Hello-Desktop','hello-desktop');
qualify_application('Field-Notes','field-notes');
qualify_application('Shift-Clock','shift-clock');

# The installed Wx::Demo launcher exposed a real PAR omission even when Perl's
# runtime probe finds UNIVERSAL.pm. Exercise the actual shared packing path.
sub qualify_universal {
    my $perl = abs_path($^X);
    die "Could not install actual UNIVERSAL::require prerequisite" if
        run_process($root, 300, $perl, '-S', 'cpanm', 'UNIVERSAL::require');
    my $project_dir = File::Spec->catdir($root,'UNIVERSAL runtime project');
    my $clean = File::Spec->catdir($root,'UNIVERSAL clean launch');
    make_path($project_dir, $clean);
    my $source = File::Spec->catfile($project_dir,'universal-runtime.pl');
    App::Martha::FileOps::write_bytes($source, <<'APP', '');
use strict;
use warnings;
use Wx;
use UNIVERSAL::require;
die "UNIVERSAL.pm not loaded" unless $INC{'UNIVERSAL.pm'};
open my $out, '>', 'universal-verified.txt' or die $!;
print {$out} "UNIVERSAL loaded\n";
close $out or die $!;
APP
    die 'UNIVERSAL source smoke failed' if run_process($project_dir,60,$perl,$source);
    my $icon = File::Spec->catfile($project_dir,'proof.ico');
    # A real 32x32 opaque magenta icon with a known pixel value, independent of shell icon cache.
    my $pixels = pack('C4',121,41,203,255) x (32*32);
    my $mask = "\0" x (4*32);
    my $dib = pack('V3v2V6',40,32,64,1,32,0,length($pixels),0,0,0,0).$pixels.$mask;
    App::Martha::FileOps::write_bytes($icon,pack('v3C4v2V2',0,1,1,32,32,0,0,1,32,length($dib),22).$dib,'');
    die 'UNIVERSAL CLI build with application icon failed' if run_process($root,600,$perl,$martha,'build',
        $project_dir,'--target','exe','--icon',$icon,'--verbose');
    my $project = File::Spec->catfile($project_dir,'universal-runtime.wxp');
    my $data = App::Martha::ProjectFormat::parse(App::Martha::FileOps::read_bytes($project));
    my $state = App::Martha::Profiles::decode_project_paths($data,$project);
    my $recipe = App::Martha::FileOps::read_bytes($state->{makefile_saved_path});
    die 'Automatic UNIVERSAL inclusion not present in the generated recipe'
        unless $recipe =~ /(?:^|\s)(?:"-M"|-M)\s+(?:"UNIVERSAL"|UNIVERSAL)(?:\s|$)/;
    die 'The selected application icon was not applied' unless $recipe =~ /ExeIcon::apply/;
    my $exe = File::Spec->catfile($project_dir,'dist','universal-runtime.exe');
    my $check = File::Spec->catfile($project_dir,'verify-icon.ps1');
    App::Martha::FileOps::write_bytes($check, <<'PS', '');
param([string]$Exe)
Add-Type -AssemblyName System.Drawing
$icon = [Drawing.Icon]::ExtractAssociatedIcon($Exe)
if (!$icon) { throw 'No associated icon' }
$bitmap = $icon.ToBitmap()
$p = $bitmap.GetPixel([int]($bitmap.Width/2),[int]($bitmap.Height/2))
if ($p.A -lt 250 -or [Math]::Abs($p.R-203) -gt 2 -or [Math]::Abs($p.G-41) -gt 2 -or [Math]::Abs($p.B-121) -gt 2) { throw "Wrong application EXE icon: $p" }
Write-Output "Verified application EXE icon: $p"
PS
    my $powershell = File::Spec->catfile($ENV{SystemRoot},'System32','WindowsPowerShell','v1.0','powershell.exe');
    my $copy = File::Spec->catfile($clean,'universal-runtime.exe');
    copy($exe,$copy) or die $!;
    {
        local $ENV{PATH}="$ENV{SystemRoot}\\System32;$ENV{SystemRoot}";
        local @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
        delete @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
        die 'Packaged UNIVERSAL runtime failed' if run_process($clean,90,$copy);
    }
    die 'Packaged app did not reach the runtime marker' unless
        App::Martha::FileOps::read_bytes(File::Spec->catfile($clean,'universal-verified.txt')) =~ /UNIVERSAL loaded/;
    print "Observed UNIVERSAL inclusion: native CLI build and standalone runtime passed.\n";
    die 'Windows did not extract the prescribed EXE icon' if
        run_process($project_dir,60,$powershell,'-NoProfile','-ExecutionPolicy','Bypass','-File',$check,$exe);
}
qualify_universal();
