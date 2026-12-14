use strict;
use warnings;
use Cwd qw(abs_path);
use File::Spec;
use File::Temp qw(tempdir);
use JSON::PP qw(decode_json);
use Wx;

my ($script, $other_perl) = @ARGV;
open my $input, '<:raw', $script or die $!;
my $code = do { local $/; <$input> };
close $input;
$code =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/ or die 'Missing Martha entry point';
eval $code or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
my $root = tempdir('Martha profiles XXXXXXXX', TMPDIR => 1, CLEANUP => 1);
my $entry = File::Spec->catfile($root, 'app.pl');
my $project = File::Spec->catfile($root, 'app.wxp');
my $build_root = $root;
$frame->_write_text_file($entry, 'print "PROFILE SOURCE ", $^X, "\n";') or die 'Cannot write fixture';
{
    no warnings 'redefine';
    local *MyFrame::_local_profiles = sub {
        [{id => '826', name => 'Other Strawberry', perl => abs_path($other_perl), dlls => []}];
    };
    local *MyFrame::_message_box = sub {
        return Wx::wxYES() if $_[1] eq 'Change Perl Environment';
        die "Unexpected dialog ($_[1]): $_[0]";
    };
    local *Wx::FileDialog::ShowModal = sub {
        die 'Wrong console Makefile default' unless $_[0]->GetFilename eq 'Martha-console.mk';
        $_[0]->SetPath(File::Spec->catfile($build_root, 'Martha-console.mk'));
        return Wx::wxID_OK();
    };
    $frame->_use_perl_script($entry);
    $frame->_switch_build_mode('console');
    my ($which) = grep { $frame->{_environment_keys}[$_] eq 'local:826' }
        0 .. $#{$frame->{_environment_keys}};
    die 'Other Perl missing from selector' unless defined $which;
    my $choice = $frame->{project_environment_choice};
    $choice->SetSelection($which);
    my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_CHOICE_SELECTED(), $choice->GetId);
    $click->SetEventObject($choice);
    $choice->GetEventHandler->ProcessEvent($click);
    my $env = $frame->_dependency_environment();
    die 'Martha stayed in its own Perl' unless lc($env->{perl}) ne lc($^X);
    die 'Target is missing its own packaging tools' unless $env->{tools}{gmake} && $env->{tools}{pp_autolink};
    $frame->_test_project_source();
    my $wait_for = sub {
        my ($pattern) = @_;
        my $until = time + 150;
        while (time < $until) {
            $frame->_drain_worker_queue();
            my $log = $frame->{txt_cmd_io}->GetValue;
            if ($log =~ $pattern) {
                die $log if $1;
                return $log;
            }
            $app->Yield;
            select undef, undef, undef, 0.1;
        }
        die $frame->{txt_cmd_io}->GetValue . "\nTimed out.";
    };
    my $output = $wait_for->(qr/\[source done\] exit_code=(\d+)/);
    my $target = $env->{perl};
    tr{\\}{/} for ($output, $target);
    die 'Source did not run under the other Perl' unless $output =~ /PROFILE SOURCE \Q$target\E/i;

    $frame->_build_project_exe();
    $wait_for->(qr/\[make done\] exit_code=(\d+)/);
    die 'No current console build' unless $frame->_has_current_build();
    my $makefile = $frame->_current_makefile_text();
    die 'Console configuration added --gui' if $makefile =~ /--gui\b/;
    die 'Console configuration has the wrong directory' unless $frame->_configured_dist_path =~ /dist-console$/;
    die 'Could not save project' unless $frame->_save_project_to_path($project);
    my $saved = decode_json($frame->_read_text_file($project));
    die 'Saved WXP is not portable' unless $saved->{version} == 7 && $saved->{source_root} eq '.'
        && $saved->{perl_script_path} eq 'app.pl' && $saved->{local_environment_id} eq '826';
    $frame->_switch_build_mode('release');
    die 'Release lost its own Perl' unless $frame->_active_environment_key eq 'current';
    die 'Release output collided with diagnostics' unless $frame->_configured_dist_path =~ /[\\\/]dist$/;
    $frame->_switch_build_mode('console');
    die 'Console lost the selected profile' unless $frame->_active_environment_key eq 'local:826';
    my $moved = File::Spec->catdir($root, 'Moved project');
    mkdir $moved or die $!;
    $frame->_write_text_file(File::Spec->catfile($moved, 'app.pl'), 'print 1;') or die $!;
    $frame->_apply_project_state($saved, File::Spec->catfile($moved, 'app.wxp'));
    die 'Moved project did not resolve its files' unless $frame->{perl_script_path}->GetValue =~ /Moved project[\\\/]app\.pl$/;
    die 'Moved project kept an old Makefile runnable' unless $frame->{_scan_failed};
    $build_root = $moved;
    $frame->{txt_cmd_io}->ChangeValue('');
    $frame->_build_project_exe();
    $wait_for->(qr/\[make done\] exit_code=(\d+)/);
    die 'Moved project could not build a current EXE' unless $frame->_has_current_build();
}
$frame->Destroy;
print "Verified named Perl, separate console build, retained configurations and moved project.\n";
