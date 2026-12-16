use strict;
use warnings;
use App::Martha::Profiles ();
use App::Martha::SourceImport ();
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Copy qw(copy);
use File::Path qw(make_path);
use File::Spec;
use File::Temp qw(tempdir);
use Time::HiRes qw(time sleep);
use Win32 ();
use Win32::Process ();
use Wx;

sub read_text {
    my ($path) = @_;
    open my $file, '<:raw', $path or die "Cannot read $path: $!";
    return do { local $/; <$file> };
}

sub write_text {
    my ($path, $text) = @_;
    open my $file, '>:raw', $path or die "Cannot write $path: $!";
    print {$file} $text or die "Cannot write $path: $!";
    close $file or die "Cannot close $path: $!";
}

sub run_isolated {
    my ($program, $cwd, @arguments) = @_;
    my $command = join ' ', map { qq{"$_"} } $program, @arguments;
    Win32::Process::Create(my $process, $program, $command, 0,
        Win32::Process::NORMAL_PRIORITY_CLASS(), $cwd) or die "Could not start $program: $^E";
    unless ($process->Wait(90_000)) {
        $process->Kill(1);
        die "Timed out running $program";
    }
    $process->GetExitCode(my $exit);
    die "$program exited with $exit" if $exit;
}

my ($program, $original) = @ARGV;
my $workspace = tempdir('Martha NHC XXXXXXXX', TMPDIR => 1, CLEANUP => 1);
my $source = File::Spec->catdir($workspace, 'Local NHC Explorer');
my $staging = File::Spec->catdir($workspace, 'Staging');
make_path($source, $staging);
my $content = read_text($original);
# Close the public app once its frame has been created and painted.
my $smoke = <<'PERL';
    if (my $marker = $ENV{MARTHA_NHC_SMOKE_MARKER}) {
        my $timer = $frame->{_martha_smoke_timer} = Wx::Timer->new($frame);
        Wx::Event::EVT_TIMER($frame, $timer, sub {
            open my $proof, '>', $marker or die $!;
            print {$proof} "NHC Explorer started\n";
            close $proof or die $!;
            $frame->Close;
        });
        $timer->Start(100, 1);
    }
PERL
$content =~ s/(\$frame->Show\(1\);\r?\n)/$1$smoke/ or die 'Could not attach the NHC startup check';
write_text(File::Spec->catfile($source, 'nhc-explorer.pl'), $content);
my $import = App::Martha::SourceImport::stage($source, $staging);
my $root = File::Spec->catdir($workspace, 'Imported NHC Explorer');
rename $import->{root}, $root or die "Could not open the imported project: $!";
my $script = File::Spec->catfile($root, 'nhc-explorer.pl');
my $makefile = File::Spec->catfile($root, 'Martha.mk');

my $code = read_text($program);
$code =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/
    or die 'Missing Martha entry point';
eval $code or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
$| = 1;

my $command = MyFrame->can('_pcdem_command');
my $fail_probe;
my $alias_probe = <<'PERL';
require Win32;
my $long = Win32::GetLongPathName($paths[0]) or die "No long path for $paths[0]\n";
my $short = Win32::GetShortPathName($long);
die "No 8.3 alias for $paths[0]\n" unless defined($short) && $short =~ /~/ && -f $short;
(my $original = $long) =~ tr{\\}{/};
(my $normalized = $short) =~ tr{\\}{/};
die "Expected a different alias for $paths[0]\n" if lc($original) eq lc($normalized);
$paths[0] = $long;
unshift @paths, $short;
PERL

my $ok = eval {
    no warnings 'redefine';
    local *MyFrame::_message_box = sub { die "Unexpected Martha dialog: $_[0]\n"; };
    local *Wx::FileDialog::ShowModal = sub { $_[0]->SetPath($makefile); return Wx::wxID_OK(); };
    local *MyFrame::_pcdem_command = sub {
        my (undef, $tool, $probe) = @_;
        if ($tool eq 'perl' && defined($probe) && $probe =~ /[\\\/]wx-toolkit\.pl\z/) {
            die "Simulated toolkit probe failure\n" if $fail_probe;
            my $probe_source = read_text($probe);
            $probe_source =~ s/^(print JSON::PP::encode_json.*)$/$alias_probe\n$1/m
                or die 'Missing toolkit probe output';
            write_text($probe, $probe_source);
        }
        return $command->(@_);
    };
    $frame->{_verbose_diagnostics} = 1;
    $frame->_apply_project_state({
        version => 6, source_root => $root, perl_script_path => $script,
        iss_fields => { app_name => 'NHC Explorer', app_version => '1.0.0' },
    }, File::Spec->catfile($root, 'NHC Explorer.wxp'));
    my ($env) = $frame->_dependency_environment;
    my $outside = File::Spec->catfile($source, 'outside.dll');
    write_text($outside, 'Outside the Perl installation');
    my $outside_alias = Win32::GetShortPathName($outside) or die 'Could not get the outside DLL alias';
    die 'Accepted a DLL outside the Perl installation' if MyFrame::_pcdem_inside($env->{root}, $outside_alias);
    my $activity = $frame->{build_activity};
    my $status = $frame->GetStatusBar;
    die 'Build indicator is visible while idle' if $activity->IsShown;
    for my $steps (['Find DLLs error', 'find_dlls_button', 1, qr/\[done\] exit_code=(\d+)/, 1],
                   ['Find DLLs', 'find_dlls_button', 1, qr/\[done\] exit_code=(\d+)/, 0],
                   ['Build EXE', 'package_build', 0, qr/\[make done\] exit_code=(\d+)/, 0]) {
        my ($label, $name, $tab, $pattern, $expected_exit) = @$steps;
        $fail_probe = $expected_exit;
        $frame->{notebook_1}->SetSelection($tab);
        $frame->{txt_cmd_io}->ChangeValue('');
        my $button = $frame->{$name};
        my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $button->GetId);
        $click->SetEventObject($button);
        $button->GetEventHandler->ProcessEvent($click);
        my ($gauge_x, $gauge_y) = $activity->GetPositionXY;
        my ($gauge_width, $gauge_height) = $activity->GetSizeWH;
        my $field = $status->GetFieldRect(2);
        die "$label did not show progress in the bottom-right status field"
            unless $activity->IsShownOnScreen && $status->GetStatusText eq 'Finding DLLs...'
                && $gauge_width > 0 && $gauge_height > 0
                && $gauge_x >= $field->GetX && $gauge_y >= $field->GetY
                && $gauge_x + $gauge_width <= $field->GetX + $field->GetWidth
                && $gauge_y + $gauge_height <= $field->GetY + $field->GetHeight;
        my $deadline = time + 150;
        my $done;
        my $showed_build_phase;
        while (time < $deadline) {
            $frame->_drain_worker_queue;
            my ($exit) = $frame->{txt_cmd_io}->GetValue =~ $pattern;
            if (defined $exit) {
                die "$label exited with $exit (expected $expected_exit)" if $exit != $expected_exit;
                $done = 1;
                last;
            }
            $showed_build_phase ||= $activity->IsShownOnScreen && $status->GetStatusText eq 'Building EXE...';
            my ($failure) = $frame->{txt_cmd_io}->GetValue =~ /\[done\] exit_code=([1-9][0-9]*)/;
            die "DLL scan exited with $failure" if $failure;
            $app->Yield;
            sleep(0.1);
        }
        die "$label did not complete" unless $done;
        die "$label left the build indicator visible" if $activity->IsShown;
        if ($expected_exit) {
            die 'Expected toolkit probe failure was not logged'
                unless $frame->{txt_cmd_io}->GetValue =~ /Simulated toolkit probe failure/;
            print "$label cleared the build indicator\n";
            next;
        }
        die 'Build EXE did not show progress after finding DLLs' if !$tab && !$showed_build_phase;
        die "$label did not accept a short toolkit path"
            unless $frame->{txt_cmd_io}->GetValue =~ /"inside_environment":1,[^\r\n]*"reported_path":"[^"\r\n]*~/;
        print "$label passed with a real 8.3 alias\n";
    }

    my $exe = $frame->_built_exe_path;
    die 'Build did not produce NHC Explorer' unless -f $exe;
    {
        my $marker = File::Spec->catfile($workspace, 'started-by-martha.txt');
        local $ENV{MARTHA_NHC_SMOKE_MARKER} = $marker;
        my $button = $frame->{package_test_exe};
        my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $button->GetId);
        $click->SetEventObject($button);
        $button->GetEventHandler->ProcessEvent($click);
        my $deadline = time + 60;
        while (time < $deadline && $frame->{txt_cmd_io}->GetValue !~ /\[exe done\]/) {
            $app->Yield;
            $frame->_drain_worker_queue;
            sleep(0.1);
        }
        die 'Test EXE did not launch NHC Explorer through Martha'
            unless -f $marker && $frame->{txt_cmd_io}->GetValue =~ /\[exe done\] exit_code=0\b/;
        print "Martha Test EXE opened NHC Explorer\n";
        unlink $marker or die "Could not reset launch marker: $!";
        $frame->_replace_output('');
        my $play=$frame->{project_play};
        die 'Play unavailable for verified EXE' unless $play->IsEnabled;
        my $play_click=Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(),$play->GetId);
        $play_click->SetEventObject($play);
        $play->GetEventHandler->ProcessEvent($play_click);
        my $play_deadline=time+60;
        while (time<$play_deadline && $frame->{txt_cmd_io}->GetValue !~ /\[exe done\]/) {
            $app->Yield; $frame->_drain_worker_queue; sleep(0.1);
        }
        die 'Play did not open the verified NHC EXE' unless -f $marker
            && $frame->{txt_cmd_io}->GetValue =~ /\[exe done\] exit_code=0\b/;
        print "Martha Play opened the verified NHC Explorer EXE\n";
    }
    require App::Martha::Provenance;
    my $provenance = $frame->_project_state_hash->{dependency_provenance};
    my $perl_report = App::Martha::Provenance::describe($provenance->{perl});
    my $dll_report = App::Martha::Provenance::describe($provenance->{dll});
    die 'PDL::NetCDF provenance is missing path or source evidence'
        unless $perl_report =~ /PDL::NetCDF[^\n]*\n[^\n]*[\\\/]PDL[\\\/]NetCDF\.pm[^\n]*\n[^\n]*Perl source scan/i;
    die 'NetCDF DLL provenance has no verified PE imports'
        unless $dll_report =~ /libnetcdf/i && $dll_report =~ /PE import table \(objdump\)/;
    my $saved_project = File::Spec->catfile($root, 'NHC Explorer.wxp');
    die 'Could not save NHC project provenance' unless $frame->_save_project_to_path($saved_project);
    my $stored = JSON::PP::decode_json($frame->_read_text_file($saved_project));
    my $read_back = App::Martha::Provenance::read_saved($stored->{dependency_provenance});
    die 'Saved project lost dependency evidence'
        unless App::Martha::Provenance::describe($read_back->{perl}) eq $perl_report
            && App::Martha::Provenance::describe($read_back->{dll}) eq $dll_report;
    print "NHC Explorer retained Perl and DLL discovery paths and PE import evidence.\n";
    $frame->{notebook_1}->SetSelection(2);
    $frame->{iss_chk_launch}->SetValue(1);
    $frame->generate_iss_preview;
    my $preview = $frame->_iss_preview_text;
    die 'NHC installer is missing the Finish-page launch option'
        unless $preview =~ /Flags:[^\r\n]*postinstall[^\r\n]*skipifsilent/ && $preview !~ /Flags:[^\r\n]*postinstall[^\r\n]*unchecked/;
    $frame->{_iss_saved_path} = File::Spec->catfile($root, 'NHC Explorer.iss');
    die 'Could not compile the NHC installer' unless $frame->compile_iss_file;
    my $compile_deadline = time + 120;
    while (time < $compile_deadline && $frame->{_installer_build_in_progress}) {
        $app->Yield;
        $frame->_drain_worker_queue;
        sleep(0.1);
    }
    my $installer = $frame->{_iss_last_installer_path};
    die 'Martha did not produce the NHC installer' unless $installer && -f $installer;

    my $isolated = File::Spec->catdir($workspace, 'Clean launch');
    make_path($isolated);
    my $relocated = File::Spec->catfile($isolated, 'nhc-explorer.exe');
    copy($exe, $relocated) or die "Could not relocate NHC Explorer: $!";
    my $marker = File::Spec->catfile($isolated, 'started.txt');
    local $ENV{MARTHA_NHC_SMOKE_MARKER} = $marker;
    local $ENV{PATH} = "$ENV{SystemRoot}\\System32;$ENV{SystemRoot}";
    local @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
    delete @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
    run_isolated($relocated, $isolated);
    die 'Relocated NHC Explorer did not open without Strawberry Perl'
        unless -f $marker && read_text($marker) =~ /\ANHC Explorer started\r?\n\z/;
    print "Relocated NHC Explorer opened with Strawberry Perl off PATH\n";

    my $recipient = File::Spec->catdir($workspace, 'Installed NHC Explorer');
    unlink $marker or die "Could not clear startup marker: $!";
    run_isolated($installer, $isolated, '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/DIR=$recipient");
    die 'Silent NHC installation unexpectedly launched the application' if -f $marker;
    my $installed = File::Spec->catfile($recipient, 'nhc-explorer.exe');
    die 'NHC Explorer was not installed' unless -f $installed;
    run_isolated($installed, $recipient);
    die 'Installed NHC Explorer did not open without Strawberry Perl'
        unless -f $marker && read_text($marker) =~ /\ANHC Explorer started\r?\n\z/;
    run_isolated(File::Spec->catfile($recipient, 'unins000.exe'), $isolated,
        '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART');
    die 'NHC Explorer remained after uninstall' if -f $installed;
    print "NHC Explorer passed clean install, launch, and uninstall with Strawberry Perl off PATH\n";
    1;
};
my $error = $@;
my $log = $frame->{txt_cmd_io}->GetValue;
$frame->Destroy;
die "$error\n$log" unless $ok;
