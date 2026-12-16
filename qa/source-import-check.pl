use strict;
use warnings;
use App::Martha::SourceImport ();
use Archive::Zip ();
use Cwd qw(abs_path);
use File::Path qw(make_path);
use Time::HiRes qw(time);
use File::Spec;
use File::Temp qw(tempdir);
use JSON::PP;
use Wx;

my $program = abs_path(shift // 'bin/martha');
my $folder_only = ($ARGV[0] // '') eq '--folder-only';
my $standalone = $ENV{MARTHA_TEST_ROOT};
my $workspace = tempdir('martha Project Space XXXXXXXX', TMPDIR => 1, CLEANUP => 1);
my $archive = File::Spec->catfile($workspace, 'demo.zip');
my $zip = Archive::Zip->new;
$zip->addString("package ImportProof; sub text { 'local module loaded' } 1;\n", 'demo/lib/ImportProof.pm');
$zip->addString("bundled resource\n", 'demo/share/message.txt');
$zip->addString("package RuntimeProof; sub text { 'forced module loaded' } 1;\n", 'demo/lib/RuntimeProof.pm');
$zip->addString("additional asset\n", 'demo/assets/sub/message.txt');
$zip->addString("upstream makefile\n", 'demo/Makefile');
$zip->addString(<<'APP', 'demo/bin/proof.pl');
use strict;
use warnings;
use Wx::Perl::Packager;
use Wx;
use ImportProof;
use PAR;
require DynaLoader;
my $success = eval {
    my $module_name = join '', 'Runtime', 'Proof.pm';
    require $module_name;
    DynaLoader::dl_load_file("$ENV{PAR_TEMP}/martha-fixture.dll", 0)
        or die DynaLoader::dl_error();
    my $asset = PAR::read_file('assets/sub/message.txt') // die 'Missing additional asset';
    my $data = PAR::read_file('share/message.txt') // die 'Missing packaged resource';
    open my $marker, '>', $ARGV[0] or die $!;
    print {$marker} ImportProof::text(), " edited=", ImportProof::edited(), "\n", $data, RuntimeProof::text(), "\n", $asset;
    close $marker or die $!;
    1;
};
if (!$success) {
    my $error = $@;
    open my $error_file, '>', "$ARGV[0].error" or die $error;
    print {$error_file} $error;
    close $error_file;
    die $error;
}
APP
die 'Cannot build ZIP fixture' unless $zip->writeToFileNamed($archive) == Archive::Zip::AZ_OK();
my $result = App::Martha::SourceImport::stage($archive, tempdir(DIR => $workspace));
die 'No program found' unless "@{$result->{programs}}" eq 'bin/proof.pl';
my $root = File::Spec->catdir($workspace, 'Imported Project');
rename $result->{root}, $root or die $!;
unlink $archive or die $!;
my $project = File::Spec->catfile($root, 'martha-project.wxp');
my $makefile = File::Spec->catfile($root, 'Martha.mk');
my $module = File::Spec->catfile($root, 'lib', 'ImportProof.pm');
open my $edit, '>>', $module or die $!;
print {$edit} "sub edited { 1 } 1;\n";
close $edit or die $!;

my $strawberry = File::Spec->rel2abs($standalone || 'C:/martha-perl');
my $dll = File::Spec->catfile($workspace, 'martha-fixture.dll');
my $c = File::Spec->catfile($workspace, 'fixture.c');
open my $code, '>', $c or die $!;
print {$code} "__declspec(dllexport) int martha_fixture(void) { return 42; }\n";
close $code or die $!;
system("$strawberry/c/bin/gcc.exe", '-shared', '-o', $dll, $c) == 0 or die 'Fixture DLL compilation failed';

$ENV{LOCALAPPDATA} = File::Spec->catdir($workspace, 'Metadata');
my $metadata = File::Spec->catdir($ENV{LOCALAPPDATA}, 'PCDEM');
make_path($metadata);
my %tools = (gmake => "$strawberry/c/bin/gmake.exe");
for my $tool (qw(pp pp_autolink wxpar)) {
    ($tools{$tool}) = grep { -f $_ } map { "$strawberry/$_/$tool.bat" } qw(perl/site/bin perl/bin);
}
my %environment = (
    id => '8f746715-fe45-4a62-8ac0-cf0bbcbdf836', name => 'PGDEM recipe 1a', root => $strawberry,
    perl => abs_path($^X), activation => "$strawberry/portableshell.bat",
    toolchainBin => "$strawberry/c/bin", tools => \%tools, readiness => { packaging => 1 },
);
unless ($standalone) {
    my $activation = "$strawberry/qa-import-activate.cmd";
    open my $cmd, '>', $activation or die $!;
    print {$cmd} "\@call \"$strawberry\\portableshell.bat\" /SETENV\n";
    close $cmd or die $!;
    $environment{activation} = $activation;
    open my $manifest, '>', File::Spec->catfile($metadata, 'martha-environments.json') or die $!;
    print {$manifest} encode_json({ schemaVersion => 1, environments => [\%environment] });
    close $manifest or die $!;
}

$| = 1;
open my $entry, '<', $program or die "Could not open $program: $!";
my $source = do { local $/; <$entry> };
close $entry;
$source =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/
    or die 'Missing Martha entry point';
eval $source or die $@;

my $app = MyApp->new;
my $window = $app->GetTopWindow;
sub wait_for_build {
    my ($step, $pattern) = @_;
    my $deadline = time + 120;
    while (time < $deadline) {
        $window->_drain_worker_queue;
        my ($exit) = $window->{txt_cmd_io}->GetValue =~ $pattern;
        if (defined $exit) {
            die "$step exited with $exit\n" if $exit;
            print "$step passed\n";
            return;
        }
        $app->Yield;
        select undef, undef, undef, 0.1;
    }
    die "$step did not finish within 120 seconds\n";
}

my $ok = eval {
    no warnings 'redefine';
    local *MyFrame::_message_box = sub { die "Martha dialog: $_[0]\n" };
    local *Wx::FileDialog::ShowModal = sub { die "Unexpected file dialog: " . $_[0]->GetTitle . "\n" };
    die 'Wrong selected environment' unless $standalone || ($window->{_pcdem_environment_id} // '') eq $environment{id};
    if ($folder_only) {
        my $choice_count = 0;
        local *MyFrame::_message_box = sub {
            my ($message, $title, undef, undef, $yes, $no) = @_;
            if ($title eq 'Working copy' && $message =~ /Use the existing source folder directly/ &&
                $yes eq 'Use Existing Folder' && $no eq 'Copy Into New Folder') {
                ++$choice_count;
                return Wx::wxNO(); # explicitly choose the safe separate project copy
            }
            die "Unexpected Martha dialog ($title): $message\n";
        };
        my $parent = File::Spec->catdir($workspace, 'Projects');
        my $copy = File::Spec->catdir($parent, 'Imported Project');
        local *MyFrame::_default_projects_folder = sub { $parent };
        local *MyFrame::_check_project_dependencies = sub { 1 };
        my @progress;
        my $pulse = Wx::ProgressDialog->can('Pulse');
        local *Wx::ProgressDialog::Pulse = sub {
            push @progress, $_[1] if defined $_[1];
            return $pulse->(@_);
        };
        my $stage = App::Martha::SourceImport->can('stage');
        local *App::Martha::SourceImport::stage = sub {
            my ($source, $staging, $check, $notify) = @_;
            return $stage->($source, $staging, $check, sub {
                $notify->(@_);
                select undef, undef, undef, 0.16;
            });
        };
        local *Wx::DirDialog::GetPath = sub { $root };
        local *Wx::DirDialog::ShowModal = sub {
            die 'Wrong folder picker' unless $_[0]->GetMessage eq 'Choose Source Folder';
            return Wx::wxID_OK();
        };
        local *Wx::Dialog::ShowModal = sub {
            my ($dialog) = @_;
            die 'Unexpected dialog' unless $dialog->GetTitle eq 'Import Project Source';
            my ($button) = grep { $_->isa('Wx::Button') && $_->GetLabel eq 'Browse Folder...' } $dialog->GetChildren;
            die 'Missing Browse Folder' unless $button;
            my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $button->GetId);
            $event->SetEventObject($button);
            $button->GetEventHandler->ProcessEvent($event);
            my @fields = grep { $_->isa('Wx::TextCtrl') } $dialog->GetChildren;
            my @values = map { $_->GetValue } @fields;
            die 'Folder selection did not update the source and destination' unless grep { $_ eq $root } @values;
            die 'Folder selection did not suggest an import destination' unless grep { $_ eq $copy } @values;
            my ($filename) = grep { $_->GetValue eq 'Imported Project.wxp' } @fields;
            die 'Missing project filename based on the folder name' unless $filename;
            $filename->SetValue('Packaging Proof');
            return Wx::wxID_OK();
        };
        my $button = $window->{project_import};
        my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $button->GetId);
        $event->SetEventObject($button);
        $button->GetEventHandler->ProcessEvent($event);
        die 'Folder import did not offer an explicit working-copy decision' unless $choice_count == 1;
        my $entry = File::Spec->catfile($copy, 'bin', 'proof.pl');
        my $wxp = File::Spec->catfile($copy, 'Packaging Proof.wxp');
        die 'Folder import did not open its Perl entry point' unless -f $entry
            && File::Spec->canonpath($window->{perl_script_path}->GetValue) eq File::Spec->canonpath($entry);
        my $saved = decode_json($window->_read_text_file($wxp));
        die 'Folder import did not save the source location' unless $saved->{source_origin}{location} eq $root;
        die 'Folder import did not enter Recent Projects' unless
            File::Spec->canonpath($window->{_recent_projects}[0]) eq File::Spec->canonpath($wxp);
        die 'No copy and entry point progress was shown' unless
            (grep { /Copying source files/ } @progress) && (grep { /Looking for Perl entry points/ } @progress);
        die 'Import completion was not shown in the status bar' unless
            $window->GetStatusBar->GetStatusText(0) =~ /Imported Imported Project[.]/;
        die 'Folder import changed the source' unless -f $module && !-e $project;
        print "Import toolbar showed progress, copied the folder, saved the chosen .wxp and added it to Recent Projects.\n";
        $window->Destroy;
        exit 0;
    }
    $window->_apply_project_state({
        version => 4, source_root => $root, source_origin => { sha256 => $result->{sha256} },
        perl_script_path => File::Spec->catfile($root, 'bin', 'proof.pl'),
        pcdem_environment_id => $standalone ? '' : $environment{id},
        force_modules => ['RuntimeProof'],
        always_include => [$dll],
        resources => ['assets'],
        iss_fields => { app_version => '1.0.0' },
    }, $project);
    die 'Could not save project' unless $window->_save_project_to_path($project);
    $window->_reset_project;
    die 'Reset kept old packaging selections' if $window->_package_modules
        || @{$window->{_always_include}} || @{$window->{_resources}};
    $window->_apply_project_state(decode_json($window->_read_text_file($project)), $project);
    die 'Lost extracted root or source edit' unless $window->_project_root_path eq $root
        && $window->_read_text_file($module) =~ /sub edited/;
    die 'Lost packaging selections' unless join(' ', $window->_package_modules) eq 'RuntimeProof'
        && $window->{_always_include}[0] eq $dll && $window->{_resources}[0] eq 'assets';

    print "Project loaded with explicit module, DLL and resource\n";
    $window->find_project_dlls;
    wait_for_build('Find DLLs', qr/\[done\] exit_code=(\d+)/);
    die 'Find DLLs did not report DLLs' unless @{$window->{_dll_report} // []};
    die 'Find DLLs created Makefile text or a file' if $window->{_pending_makefile} || -e $makefile;
    $window->{txt_cmd_io}->ChangeValue('');

    $window->generate_project_makefile;
    wait_for_build('Generate', qr/\[done\] exit_code=(\d+)/);
    my $text = $window->{_pending_makefile} // '';
    die "Missing packaging inputs: $text" unless $text =~ /"?-I"? "[^"]+\/lib"/
        && $text =~ /"?--addfile"? "[^"]+share;share"/ && $text =~ /"?--addfile"? "[^"]+assets;assets"/
        && $text =~ /"?-M"? "RuntimeProof"/ && $text =~ /"?--link"? "[^"]+martha-fixture[.]dll"/;
    die 'Generate wrote without Save' if -e $makefile;
    {
        local *Wx::FileDialog::ShowModal = sub {
            die 'Missing preferred Makefile name' unless $_[0]->GetFilename eq 'Martha.mk';
            $_[0]->SetPath($makefile);
            Wx::wxID_OK();
        };
        $window->_save_generated_makefile;
    }
    die 'Save failed' unless -f $makefile && !$window->{_pending_makefile};

    print "Saved Makefile\n";
    {
        # A developer may start Martha from a shell that exports SHELL.
        local $ENV{SHELL} = 'bash.exe';
        $window->run_makefile_file;
    }
    wait_for_build('Run Makefile', qr/\[make done\] exit_code=(\d+)/);
    my ($exe) = $window->_resolve_exe_from_makefile($window->_current_makefile_text);
    die 'Build did not produce EXE' unless -f $exe;
    my $upstream = $window->_read_text_file(File::Spec->catfile($root, 'Makefile'));
    die 'Overwrote upstream Makefile' unless $upstream =~ /\Aupstream makefile\s*\z/;
    my $marker = File::Spec->catfile($workspace, 'result.txt');
    my $relocated = File::Spec->catfile($workspace, 'relocated.exe');
    $window->_export_portable_zip();
    my $portable = Archive::Zip->new;
    my $archive = File::Spec->catfile($root, 'release', 'proof-1.0.0-portable.zip');
    die 'Could not open portable ZIP' unless $portable->read($archive) == Archive::Zip::AZ_OK();
    die 'Could not relocate portable EXE' unless $portable->extractMember('proof.exe', $relocated)
        == Archive::Zip::AZ_OK();
    unlink($dll) or die "Could not remove source DLL: $!";
    local $ENV{PATH} = "$ENV{SystemRoot}\\System32;$ENV{SystemRoot}";
    local @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
    delete @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
    require Win32::Process;
    print "Launching the relocated EXE with the development Perl off PATH\n";
    Win32::Process::Create(my $process, $relocated, qq{"$relocated" "$marker"}, 0,
        Win32::Process::NORMAL_PRIORITY_CLASS(), $workspace)
        or die "Could not start the relocated EXE: $^E\n";
    unless ($process->Wait(60_000)) {
        $process->Kill(1);
        die "Relocated EXE did not exit within 60 seconds\n";
    }
    $process->GetExitCode(my $launch);
    die "Relocated EXE failed with exit code $launch: " . $window->_read_text_file("$marker.error")
        if $launch || -e "$marker.error";
    die 'Relocated EXE could not load its DLL, forced module or bundled resources'
        unless $window->_read_text_file($marker)
            =~ /\Alocal module loaded edited=1\r?\nbundled resource\r?\nforced module loaded\r?\nadditional asset\r?\n\z/;
    print "Separate scan, generation and save passed. The relocated portable EXE loaded the DLL, forced module and resources.\n";
    1;
};
my $error = $@;
warn $error, $window->{package_output}->GetValue unless $ok;
$window->Destroy;
exit($ok ? 0 : 1);
