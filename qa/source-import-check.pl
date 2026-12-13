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

my $exit = 1;
my $main_loop = \&Wx::App::MainLoop;
{
    no warnings 'redefine';
    *Wx::App::MainLoop = sub {
        my ($app) = @_;
        my $window = $app->GetTopWindow;
        my $timer = Wx::Timer->new($window);
        my $phase = 'open';
        my $deadline = time + 600;
        my $check = sub {
            die 'Timed out waiting for ' . $phase . "\n" . $window->{txt_cmd_io}->GetValue if time > $deadline;
            if ($phase eq 'open') {
                die 'Wrong selected environment' unless $standalone || ($window->{_pcdem_environment_id} // '') eq $environment{id};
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
                $window->start_new_project;
                $window->_apply_project_state(decode_json($window->_read_text_file($project)), $project);
                die 'Lost extracted root or source edit' unless $window->_project_root_path eq $root
                    && $window->_read_text_file($module) =~ /sub edited/;
                die 'Lost packaging selections' unless join(' ', $window->_package_modules) eq 'RuntimeProof'
                    && $window->{_always_include}[0] eq $dll && $window->{_resources}[0] eq 'assets';
                $phase = 'find';
                $window->find_project_dlls;
            } elsif ($phase eq 'find' && $window->{txt_cmd_io}->GetValue =~ /\[done\] exit_code=(\d+)/) {
                die $window->{txt_cmd_io}->GetValue if $1;
                die 'Find DLLs did not report DLLs' unless @{$window->{_dll_report} // []};
                die 'Find DLLs created Makefile text or a file' if $window->{_pending_makefile} || -e $makefile;
                $window->{txt_cmd_io}->ChangeValue('');
                $phase = 'scan';
                $window->generate_project_makefile;
            } elsif ($phase eq 'scan' && $window->{txt_cmd_io}->GetValue =~ /\[done\] exit_code=(\d+)/) {
                die $window->{txt_cmd_io}->GetValue if $1;
                my $text = $window->{_pending_makefile} // '';
                die "Missing packaging inputs: $text" unless $text =~ /-I "[^"]+\/lib"/
                    && $text =~ /--addfile "[^"]+share;share"/ && $text =~ /--addfile "[^"]+assets;assets"/
                    && $text =~ /-M "RuntimeProof"/ && $text =~ /--link "[^"]+martha-fixture[.]dll"/;
                die 'Generate wrote without Save' if -e $makefile;
                {
                    local *Wx::FileDialog::ShowModal = sub {
                        die 'Missing preferred Makefile name' unless $_[0]->GetFilename eq 'Martha.mk';
                        $_[0]->SetPath($makefile);
                        Wx::wxID_OK();
                    };
                    $window->save_project_makefile;
                }
                die 'Save failed' unless -f $makefile && !$window->{_pending_makefile};
                $phase = 'build';
                $window->run_makefile_file;
            } elsif ($phase eq 'build' && $window->{txt_cmd_io}->GetValue =~ /\[make done\] exit_code=(\d+)/) {
                die $window->{txt_cmd_io}->GetValue if $1;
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
                my $previous = Cwd::getcwd();
                chdir $workspace or die $!;
                my $launch = system { $relocated } $relocated, $marker;
                chdir $previous or die $!;
                die "Relocated EXE failed with exit status $launch: " . $window->_read_text_file("$marker.error")
                    if $launch || -e "$marker.error";
                die 'Relocated EXE could not load its DLL, forced module or bundled resources'
                    unless $window->_read_text_file($marker)
                        =~ /\Alocal module loaded edited=1\r?\nbundled resource\r?\nforced module loaded\r?\nadditional asset\r?\n\z/;
                print "Separate scan, generation and save passed. The relocated portable EXE loaded the DLL, forced module and resources.\n";
                $exit = 0;
                $timer->Stop;
                $window->Close(1);
            }
        };
        Wx::Event::EVT_TIMER($window, $timer->GetId, sub {
            return if eval { $check->(); 1 };
            my $error = $@;
            warn "Packaging check failed in phase $phase: $error", $window->{package_output}->GetValue;
            $timer->Stop;
            $window->Close(1);
        });
        $timer->Start(100);
        $main_loop->($app);
    };
}
do $program;
die $@ if $@;
exit $exit;
