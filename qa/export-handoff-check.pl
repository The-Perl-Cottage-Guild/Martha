use strict;
use warnings;
use Archive::Zip ();
use Cwd qw(abs_path);
use Digest::SHA qw(sha256_hex);
use File::Path qw(make_path);
use File::Spec;
use File::Temp qw(tempdir);
use JSON::PP qw(decode_json);
use Time::HiRes qw(time sleep);
use Win32::Process ();
use Wx;

my $script = abs_path(shift // 'bin/martha');
my $example = abs_path(shift // 'share/export-example');
my $workspace = tempdir('Martha exported project XXXXXXXX', TMPDIR => 1, CLEANUP => 1);
my $sandbox = "$workspace/Unrelated working directory";
my $recipient = "$workspace/Installed application";
my $portable = "$workspace/Relocated portable ZIP";
make_path($sandbox, $portable);
$| = 1;

require App::Martha::SourceImport;
my $zip = Archive::Zip->new;
die 'Could not create source ZIP' unless $zip->addTree($example, 'export-demo') == Archive::Zip::AZ_OK();
my $archive = "$workspace/export.zip";
die 'Could not write source ZIP' unless $zip->writeToFileNamed($archive) == Archive::Zip::AZ_OK();
my $import = App::Martha::SourceImport::stage($archive, $workspace);
die 'Expected a single entry script' unless "@{$import->{programs}}" eq 'app.pl';
my $root = $import->{root};
my $project = "$root/martha-project.wxp";

sub read_file {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "Cannot read $path: $!";
    return do { local $/; <$fh> };
}

my $code = read_file($script);
$code =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/ or die 'Missing Martha entry point';
eval $code or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;

sub run {
    my ($program, @args) = @_;
    my $path = File::Spec->canonpath($program);
    my $command = join ' ', map { /\s/ ? qq{"$_"} : $_ } ($path, @args);
    Win32::Process::Create(my $process, $path, $command, 0, Win32::Process::NORMAL_PRIORITY_CLASS(), $sandbox)
        or die "Could not launch $path: $^E";
    unless ($process->Wait(90_000)) {
        $process->Kill(1);
        die "Timed out running $path";
    }
    $process->GetExitCode(my $exit);
    die "$path exited with $exit" if $exit;
}

sub wait_for {
    my ($pattern) = @_;
    my $deadline = time + 150;
    while (time < $deadline) {
        $frame->_drain_worker_queue;
        my ($exit) = $frame->{txt_cmd_io}->GetValue =~ $pattern;
        if (defined $exit) {
            die $frame->{txt_cmd_io}->GetValue if $exit;
            return;
        }
        $app->Yield;
        sleep(0.1);
    }
    die "Build timeout\n" . $frame->{txt_cmd_io}->GetValue;
}

sub check_app {
    my ($version, $program, @args) = @_;
    my $marker = "$workspace/proof.txt";
    unlink grep { -f $_ } ($marker, "$marker.error");
    local $ENV{PATH} = "$ENV{SystemRoot}\\System32;$ENV{SystemRoot}" if $program ne $^X;
    eval { run($program, @args, '--smoke-test', $marker); 1 } or do {
        my $error = $@;
        die $error . (-f "$marker.error" ? read_file("$marker.error") : "No startup log\n")
            . (-f $marker ? 'The click and bitmap checks completed before the process failed.' : '');
    };
    die "Wrong layout in $program" unless read_file($marker) =~ /\AExport demo \Q$version\E\r?\n\z/;
}

my $id;
my $overwrite_count = 0;
my $handler = sha256_hex(read_file("$root/lib/Demo/Handlers.pm"));
my $ok = eval {
    no warnings 'redefine';
    local *MyFrame::_message_box = sub {
        my ($message, $title) = @_;
        if ($title eq 'Review Makefile Changes' && $message =~ /\AThe generated Makefile differs from the saved file[.]/) {
            die 'Overwrite prompt did not identify the owned generated Makefile' unless ref($_[6]) eq 'SCALAR';
            die 'Unexpected overwrite preference' if ${$_[6]};
            ++$overwrite_count;
            return Wx::wxYES(); # Confirm only this managed change; never remember it.
        }
        if ($title eq 'Review Installer Changes' && $message =~ /installer script differs/) {
            die 'Installer overwrite prompt lacks its independent preference' unless ref($_[6]) eq 'SCALAR' &&
                $_[7] eq 'Always overwrite generated installer scripts for this project';
            return Wx::wxYES();
        }
        die "Unexpected dialog ($title): $message";
    };
    local *Wx::FileDialog::ShowModal = sub {
        $_[0]->SetPath("$root/Martha.mk");
        return Wx::wxID_OK();
    };
    $frame->_apply_project_state({
        version => 6, source_root => $root, perl_script_path => "$root/app.pl",
        force_modules => ['Wx::Perl::Packager'],
        iss_fields => { app_name => 'Martha Export Acceptance', app_version => '1.0.0', install_scope => 0 },
    }, $project);
    for my $version ('1.0.0', '1.1.0') {
        if ($id) {
            $frame->_apply_project_state(decode_json(read_file($project)), $project);
            my $layout = "$root/lib/Demo/Frame.pm";
            my $text = read_file($layout);
            $text =~ s/Export demo 1\.0\.0/Export demo 1.1.0/ or die 'Missing generated layout marker';
            die 'Could not replace layout' unless $frame->_write_text_file($layout, $text);
            die 'Regeneration changed the handler' unless sha256_hex(read_file("$root/lib/Demo/Handlers.pm")) eq $handler;
        }
        check_app($version, $^X, "$root/app.pl");
        $frame->{iss_app_version}->SetValue($version);
        $frame->{txt_cmd_io}->ChangeValue('');
        $frame->generate_project_makefile;
        wait_for(qr/\[done\] exit_code=(\d+)/);
        my $makefile = $frame->{_pending_makefile};
        die 'Missing source fingerprint or share mapping'
            unless $makefile =~ /^# Martha source digest: [a-f0-9]{64}/m && $makefile =~ /share;share/;
        die 'Could not save generated Makefile' unless $frame->_save_generated_makefile;
        $frame->run_makefile_file;
        wait_for(qr/\[make done\] exit_code=(\d+)/);
        die 'A successful build did not verify its Makefile'
            unless ($frame->{_packaging_checks}{build} // '') eq $frame->_packaging_stage_keys->{build};
        $frame->_export_portable_zip();
        my $payload = Archive::Zip->new;
        my $exe = "$portable/app.exe";
        die 'Could not extract portable EXE' unless
            $payload->read("$root/release/app-$version-portable.zip") == Archive::Zip::AZ_OK()
            && $payload->extractMember('app.exe', $exe) == Archive::Zip::AZ_OK();
        check_app($version, $exe);
        $frame->{notebook_1}->SetSelection(2);
        $frame->{iss_chk_launch}->SetValue(1);
        $frame->generate_iss_preview;
        my $preview = $frame->_iss_preview_text;
        die 'Generated installer does not offer a checked Finish-page launch'
            unless $preview =~ /Flags:[^\r\n]*postinstall[^\r\n]*skipifsilent/ && $preview !~ /Flags:[^\r\n]*postinstall[^\r\n]*unchecked/;
        my ($actual) = $preview =~ /^AppId=([^\r\n]+)$/m;
        die 'Installer identity or scope changed' unless $actual && (!$id || $actual eq $id)
            && $preview =~ /^PrivilegesRequired=lowest$/m;
        $id = $actual;
        die 'Could not save Martha project' unless $frame->_save_project_to_path($project);
        my $iss = "$root/export.iss";
        $frame->{_iss_saved_path} = $iss; # Let the real compiler handler save or update it.
        die 'Martha did not start installer compilation' unless $frame->compile_iss_file;
        wait_for(qr/\[iss compile done\] exit_code=(\d+)/);
        my ($base) = $preview =~ /^OutputBaseFilename=([^\r\n]+)$/m;
        my $setup = "$root/release/$base.exe";
        my @location = $version eq '1.0.0' ? ("/DIR=$recipient") : ();
        run($setup, '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', @location);
        check_app($version, "$recipient/app.exe");
        if ($version eq '1.0.0') {
            open my $state, '>', "$recipient/preferences.txt" or die $!;
            print {$state} "user preferences\n";
            close $state;
            my $checks = $frame->_packaging_stage_keys;
            # These three checks were performed with explicit smoke-test
            # arguments and an isolated install directory above.
            $frame->{_packaging_checks}{$_} = $checks->{$_} for qw(source exe install);
            die 'Could not save verified workflow' unless $frame->_save_project_to_path($project);
            $frame->_apply_project_state(decode_json(read_file($project)), $project);
            $frame->{notebook_1}->SetSelection(0);
            $frame->_refresh_packaging_dashboard;
            my $button = $frame->{package_build_through};
            unless ($button->IsEnabled) {
                my $restored = $frame->_packaging_stage_keys;
                my @changed = grep { ($frame->{_packaging_checks}{$_} // '') ne $restored->{$_} } sort keys %$restored;
                die "Verified workflow was not restored. Changed stages: @changed; "
                    . "installer needs review: " . ($frame->{_review_installer_preview} // 0)
                    . "; Makefile: $frame->{_makefile_saved_path}; script: $frame->{_iss_saved_path}";
            }
            my $source = read_file("$root/app.pl") . "\n# Edit the source outside Martha.\n";
            die 'Could not edit source' unless $frame->_write_text_file("$root/app.pl", $source);
            $frame->{txt_cmd_io}->ChangeValue('');
            my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $button->GetId);
            $click->SetEventObject($button);
            $button->GetEventHandler->ProcessEvent($click);
            wait_for(qr/\[iss compile done\] exit_code=(\d+)/);
            die 'Build Through Installer did not produce a current EXE and installer'
                unless $frame->_has_current_build && -f $setup;
            # Retain the newly generated Makefile and installer ownership
            # before reopening for the next release. A previous WXP is not
            # permission to silently overwrite files changed since that save.
            die 'Could not save repeated-build project' unless $frame->_save_project_to_path($project);
            print "Reopened a verified project and built through installer after a source edit.\n";
        }
        print "Passed source, relocated ZIP and installed build $version\n";
    }
    die 'Expected individual review of both source changes' unless $overwrite_count >= 2;
    die 'Upgrade lost user file' unless read_file("$recipient/preferences.txt") =~ /^user preferences/;
    opendir my $dir, $recipient or die $!;
    my @uninstallers = grep { /\Aunins\d+[.]exe\z/i } readdir $dir;
    closedir $dir;
    die 'Expected a single uninstaller after upgrade' unless @uninstallers == 1;
    run("$recipient/$uninstallers[0]", '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART');
    die 'Uninstaller left the application behind' if -f "$recipient/app.exe";
    1;
};
my $error = $@;
$frame->Destroy;
die $error unless $ok;
print "Two-version per-user upgrade and uninstall passed\n";
