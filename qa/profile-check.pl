use strict;
use warnings;
use Cwd qw(abs_path);
use Carp qw(confess);
use File::Spec;
use File::Temp qw(tempdir);
use JSON::PP qw(decode_json);
use Wx;

my ($script, $other_perl, $scope) = @ARGV;
my $settings_only = ($scope // '') eq '--settings-only';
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
my $output_dir = File::Spec->catdir($root, 'Fresh output folder');
my $output_exe = File::Spec->catfile($output_dir, 'example.exe');
my $before_build = MyFrame::_packaging_path_key($output_exe);
mkdir $output_dir or die "Cannot create test output directory: $!";
$frame->_write_text_file($output_exe, 'fixture') or die 'Cannot write test output';
die 'Creating the output directory and EXE changed the dashboard path key'
    unless MyFrame::_packaging_path_key($output_exe) eq $before_build;
$frame->_write_text_file($entry, <<'PERL') or die 'Cannot write fixture';
print "PROFILE SOURCE ", $^X, "\n";
if ($ENV{MARTHA_TEST_EXE_FAILURE}) {
    open my $console, '<', 'CONIN$' or die "Console input device unavailable: $!\n";
    close $console;
    print "PROFILE CONSOLE ATTACHED\n";
    warn "PROFILE FIXTURE stderr\n";
    exit 7;
}
PERL
sub click {
    my ($dialog, $label) = @_;
    my ($button) = grep { $_->isa('Wx::Button') && $_->GetLabel eq $label } $dialog->GetChildren;
    die "Missing $label button" unless $button && $button->IsEnabled;
    my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $button->GetId);
    $event->SetEventObject($button);
    $button->GetEventHandler->ProcessEvent($event);
}

{
    no warnings 'redefine';
    my $preferences = File::Spec->catfile($root, 'settings.ini');
    local *MyFrame::_preferences_config = sub {
        Wx::FileConfig->new('Martha', 'PerlCommunity.org', $preferences, '', Wx::wxCONFIG_USE_LOCAL_FILE());
    };
    my ($reported_failure, $attempts, $opening) = (0, 0, 0);
    local *MyFrame::_message_box = sub {
        return Wx::wxYES() if $_[1] eq 'Change Perl Environment';
        if ($_[1] eq 'Perl Environments' && $_[0] =~ /mocked disk failure/) {
            ++$reported_failure;
            return Wx::wxOK();
        }
        confess "Unexpected dialog ($_[1]) on opening $opening, save $attempts: <$_[0]>";
    };
    require App::Martha::Strawberry;
    my $test_env = App::Martha::Strawberry::layout($other_perl) or die 'Missing alternate Perl layout';
    opendir my $runtime, $test_env->{toolchainBin} or die "Cannot read the compiler's DLL directory: $!";
    my @runtime_dlls = sort grep { /[.]dll\z/i } readdir $runtime;
    closedir $runtime;
    my ($dll_name) = grep { /^libgcc_s_seh/i } @runtime_dlls;
    $dll_name //= $runtime_dlls[0] // die 'No DLLs in the alternate Perl compiler directory';
    my $dll_path = File::Spec->catfile($test_env->{toolchainBin}, $dll_name);
    my $profile_name = '(TEST) Strawberry Perl with PDL';
    $frame->_use_perl_script($entry);
    $frame->_switch_build_mode('console');
    {
        my $save = MyFrame->can('_save_local_profiles');
        local *MyFrame::_save_local_profiles = sub {
            die "mocked disk failure\n" if ++$attempts == 1;
            return $save->(@_);
        };
        local *Wx::TextEntryDialog::ShowModal = sub {
            $_[0]->SetValue($profile_name);
            return Wx::wxID_OK();
        };
        local *Wx::FileDialog::ShowModal = sub {
            $_[0]->SetPath($_[0]->GetMessage eq 'Choose Strawberry perl.exe' ? $other_perl : $dll_path);
            return Wx::wxID_OK();
        };
        local *Wx::FileDialog::GetPaths = sub { ($dll_path) };
        local *Wx::Dialog::ShowModal = sub {
            my ($dialog) = @_;
            die 'Expected Perl Environments dialog' unless $dialog->GetTitle eq 'Perl Environments';
            if (++$opening == 1) {
                click($dialog, 'Add...');
                click($dialog, 'Choose DLLs...');
            }
            my ($list) = grep { $_->isa('Wx::ListBox') } $dialog->GetChildren;
            my ($details) = grep { $_->isa('Wx::TextCtrl') } $dialog->GetChildren;
            die 'Profile disappeared from the dialog' unless $list->GetCount == 2
                && $list->GetString($list->GetSelection) eq $profile_name;
            die 'DLL list disappeared from the dialog' unless $details->GetValue =~ /\Q$dll_name\E/i;
            return $opening > 2 ? Wx::wxID_CANCEL() : Wx::wxID_OK();
        };
        $frame->select_pcdem_environment();
        die 'Save failure did not keep the pending settings available for retry'
            unless $reported_failure == 1 && $attempts == 2;
        $frame->select_pcdem_environment();
        die 'Could not reopen the saved profile' unless $opening == 3;
    }
    my $disk = MyFrame::_local_profiles();
    die 'The profile name or DLL list was not persisted' unless @$disk == 1
        && $disk->[0]{name} eq $profile_name && @{$disk->[0]{dlls}} == 1;
    my $profile_id = $disk->[0]{id};
    my $key = "local:$profile_id";
    die 'Save and Use did not activate the saved Perl' unless $frame->_active_environment_key eq $key;
    die 'The status bar did not show the saved profile name'
        unless $frame->GetStatusBar->GetStatusText(1) =~ /\A\Q$profile_name\E \| /;
    my @stored_dlls = $frame->_selected_profile_dlls($frame->_dependency_environment());
    die 'The saved DLL did not resolve from the registered Perl tree'
        unless @stored_dlls == 1 && lc($stored_dlls[0]) eq lc(App::Martha::Profiles::canonical_path($dll_path));
    print "Verified profile and DLL persistence through Save and Use, retry, and reopen.\n";
    {
        # Leave dependency discovery to the original packaging fixture. The
        # compiler DLL used above may share a name with a private wxWidgets DLL.
        local *Wx::Dialog::ShowModal = sub {
            click($_[0], 'Clear DLLs');
            return Wx::wxID_OK();
        };
        $frame->select_pcdem_environment();
        die 'Clearing saved DLL choices did not reach disk' if @{MyFrame::_local_profiles()->[0]{dlls}};
    }
    if ($settings_only) {
        $frame->Destroy;
        exit 0;
    }
    local *Wx::FileDialog::ShowModal = sub {
        die 'Wrong console Makefile default' unless $_[0]->GetFilename eq 'Martha-console.mk';
        $_[0]->SetPath(File::Spec->catfile($build_root, 'Martha-console.mk'));
        return Wx::wxID_OK();
    };
    my ($which) = grep { $frame->{_environment_keys}[$_] eq $key }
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
        my ($pattern, $expected_exit) = @_;
        $expected_exit //= 0;
        my $until = time + 150;
        while (time < $until) {
            $frame->_drain_worker_queue();
            my $log = $frame->{txt_cmd_io}->GetValue;
            if ($log =~ $pattern) {
                die $log if $1 != $expected_exit;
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
    $frame->_refresh_packaging_dashboard;
    die 'New console build not marked complete' unless $frame->{_packaging_controls}{build}[1]->GetLabel =~ /Complete/;
    die 'Package App was disabled after build' unless $frame->{package_build_through}->IsEnabled;
    die 'Show console produced a GUI executable' unless MyFrame::_pe_subsystem($frame->_built_exe_path) == 3;
    {
        local $ENV{MARTHA_TEST_EXE_FAILURE} = 1;
        $frame->{txt_cmd_io}->ChangeValue('');
        $frame->run_exe_file;
        my $test = $wait_for->(qr/\[exe done\] exit_code=(\d+)/, 7);
        die 'Test EXE did not capture both streams and the failing exit code'
            unless $test =~ /PROFILE SOURCE/ && $test =~ /PROFILE FIXTURE stderr/
                && $test =~ /PROFILE CONSOLE ATTACHED/;
        print "Test EXE captured stdout, stderr, and exit 7.\n";
    }
    my $makefile = $frame->_current_makefile_text();
    die 'Console configuration added --gui' if $makefile =~ /--gui\b/;
    die 'Console configuration has the wrong directory' unless $frame->_configured_dist_path =~ /dist-console$/;
    die 'Could not save project' unless $frame->_save_project_to_path($project);
    my $saved = decode_json($frame->_read_text_file($project));
    require App::Martha::ProjectFormat;
    App::Martha::ProjectFormat::validate($saved);
    my $invalid = File::Spec->catfile($root, 'future.wxp');
    $frame->_write_text_file($invalid, '{"format":"wxperl-helper-project","version":99}', 1) or die 'Cannot write future project fixture';
    {
        my $before = $frame->_project_settings_signature();
        my $destination = $frame->{_project_saved_path};
        my $draft = $frame->{_import_draft_marker};
        no warnings 'redefine';
        local *MyFrame::_message_box = sub {
            die "Unexpected dialog: $_[0]" unless $_[1] eq 'Open Project' && $_[0] =~ /Unsupported project version/;
            return Wx::wxOK();
        };
        die 'Future project was accepted' if $frame->_open_project_from_path($invalid);
        die 'Rejected project changed the active session' unless $frame->_project_settings_signature eq $before
            && $frame->{_project_saved_path} eq $destination
            && ($frame->{_import_draft_marker} // '') eq ($draft // '');
    }

    die 'Saved WXP is not portable' unless $saved->{version} == 8 && $saved->{source_root} eq '.'
        && $saved->{perl_script_path} eq 'app.pl' && $saved->{local_environment_id} eq $profile_id;
    $frame->_switch_build_mode('release');
    die 'Unbuilt release configuration reports success' if $frame->{_packaging_controls}{build}[1]->GetLabel =~ /Complete|Up to date/;
    die 'Unbuilt release configuration disables Run EXE or Package App'
        unless $frame->{package_test_exe}->IsEnabled && $frame->{package_build_through}->IsEnabled;
    die 'Unbuilt release configuration enables ZIP' if $frame->{package_zip}->IsEnabled;
    die 'Release lost its own Perl' unless $frame->_active_environment_key eq 'current';
    die 'Release status did not identify Current Strawberry Perl'
        unless $frame->GetStatusBar->GetStatusText(1) =~ /\ACurrent Strawberry Perl \| /;
    die 'Release output collided with diagnostics' unless $frame->_configured_dist_path =~ /[\\\/]dist$/;
    {
        local *Wx::FileDialog::ShowModal = sub {
            $_[0]->SetPath(File::Spec->catfile($root, 'Martha.mk'));
            return Wx::wxID_OK();
        };
        $frame->{txt_cmd_io}->ChangeValue('');
        $frame->_build_project_exe();
        $wait_for->(qr/\[make done\] exit_code=(\d+)/);
        die 'Hide console did not produce a GUI executable'
            unless MyFrame::_pe_subsystem($frame->_built_exe_path) == 2;
    }
    $frame->_switch_build_mode('console');
    die 'Console lost the selected profile' unless $frame->_active_environment_key eq $key;
    die 'Switching back lost the existing console build' unless $frame->_has_current_build();
    die 'Retained console build was not marked complete' unless $frame->{_packaging_controls}{build}[1]->GetLabel =~ /Complete\z/;
    {
        my $path = $frame->_built_exe_path;
        my $backup = "$path.saved";
        rename $path, $backup or die $!;
        my @warnings;
        {
            local $SIG{__WARN__} = sub { push @warnings, @_ };
            $frame->_refresh_packaging_dashboard;
            die 'Missing EXE incorrectly validates' if $frame->_has_current_build;
        }
        die "Missing EXE generated diagnostics warnings: @warnings" if @warnings;
        die 'Missing EXE was marked complete' unless $frame->{_packaging_controls}{build}[1]->GetLabel =~ /EXE missing/;
        die 'Missing EXE enables ZIP' if $frame->{package_zip}->IsEnabled;
        rename $backup, $path or die $!;
    }
    {
        my $original = $frame->_read_text_file($entry);
        $frame->_write_text_file($entry, "$original\n# source edited\n") or die $!;
        $frame->_refresh_packaging_dashboard;
        die 'External edit did not invalidate console build' unless $frame->{_packaging_controls}{build}[1]->GetLabel =~ /Source changed/;
        die 'Stale executable cannot be reviewed' unless $frame->{package_test_exe}->IsEnabled;
        die 'Stale executable enables ZIP' if $frame->{package_zip}->IsEnabled;
        $frame->_write_text_file($entry, $original) or die $!;
        die 'Restored source did not retain build' unless $frame->_has_current_build;
    }
    $frame->_switch_build_mode('release');
    die 'Switching back lost the existing GUI build' unless $frame->_has_current_build();
    $frame->_switch_build_mode('console');
    die 'Could not save both builds' unless $frame->_save_project_to_path($project);
    $saved = decode_json($frame->_read_text_file($project));
    {
        local $frame->{_verbose_diagnostics} = 1;
        $frame->_apply_project_state($saved, $project);
    }
    unless ($frame->_has_current_build()) {
        my @details = grep /Validate retained build|Startup behavior switched/, split /\n/, $frame->{txt_cmd_io}->GetValue;
        my (undef, $reason) = $frame->_build_validity(1);
        die "Reopening lost the current console build ($reason). @details";
    }
    $frame->_switch_build_mode('release');
    die 'Reopening lost the saved GUI build' unless $frame->_has_current_build();
    $frame->_switch_build_mode('console');
    print "Run EXE attached a console and both startup modes retained their builds.\n";
    {
        my $saved_makefile = $frame->{_makefile_saved_path};
        my $original = $frame->_current_makefile_text;
        my $config = MyFrame::_preferences_config();
        die 'Overwrite preference is on by default' unless $config->Read('AlwaysOverwriteMakefiles', '0') eq '0';
        $frame->{_pending_makefile} = $original;
        $frame->{_pending_recipe_key} = $frame->_makefile_inputs;
        die 'Identical Makefile save failed' unless $frame->_save_generated_makefile;
        die 'Identical Makefile save invalidated the EXE' unless $frame->_has_current_build;
        my $changed = "$original\n# test overwrite preference\n";
        $frame->{_pending_makefile} = $changed;
        $frame->{_pending_recipe_key} = $frame->_makefile_inputs;
        {
            local *MyFrame::_message_box = sub {
                die 'Unexpected overwrite dialog' unless $_[1] eq 'Review Makefile Changes' && ref($_[6]) eq 'SCALAR';
                ${$_[6]} = 1;
                return Wx::wxCANCEL();
            };
            die 'Cancelled overwrite succeeded' if $frame->_save_generated_makefile;
        }
        die 'Cancel remembered overwrite' if MyFrame::_preferences_config()->Read('AlwaysOverwriteMakefiles', '0') eq '1';
        die 'Cancel modified original Makefile' unless $frame->_read_text_file($saved_makefile) eq $original;
        {
            local *MyFrame::_message_box = sub {
                die 'Unexpected overwrite dialog' unless $_[1] eq 'Review Makefile Changes' && ref($_[6]) eq 'SCALAR';
                ${$_[6]} = 1;
                return Wx::wxYES();
            };
            die 'Confirmed overwrite failed' unless $frame->_save_generated_makefile;
        }
        die 'Overwrite preference was not saved' unless MyFrame::_preferences_config()->Read('AlwaysOverwriteMakefiles', '0') eq '1';
        $frame->{_pending_makefile} = $original;
        $frame->{_pending_recipe_key} = $frame->_makefile_inputs;
        die 'Remembered overwrite failed' unless $frame->_save_generated_makefile;
        $config->Write('AlwaysOverwriteMakefiles', '0');
        $config->Flush or die 'Could not reset test preference';
    }
    my $moved = File::Spec->catdir($root, 'Moved project');
    mkdir $moved or die $!;
    $frame->_write_text_file(File::Spec->catfile($moved, 'app.pl'), 'print 1;') or die $!;
    $frame->_apply_project_state($saved, File::Spec->catfile($moved, 'app.wxp'));
    die 'Moved project did not resolve its files' unless $frame->{perl_script_path}->GetValue =~ /Moved project[\\\/]app\.pl$/;
    die 'Reopened project status lost the saved Perl profile name'
        unless $frame->GetStatusBar->GetStatusText(1) =~ /\A\Q$profile_name\E \| /;
    die 'Moved project kept an old Makefile runnable' unless $frame->{_scan_failed};
    $build_root = $moved;
    $frame->{txt_cmd_io}->ChangeValue('');
    $frame->_build_project_exe();
    $wait_for->(qr/\[make done\] exit_code=(\d+)/);
    die 'Moved project could not build a current EXE' unless $frame->_has_current_build();
}
$frame->Destroy;
print "Verified named Perl, separate console build, retained configurations and moved project.\n";
