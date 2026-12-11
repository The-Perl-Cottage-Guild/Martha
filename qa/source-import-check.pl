use strict;
use warnings;
use App::Martha::SourceImport ();
use Archive::Zip ();
use Cwd qw(abs_path);
use File::Path qw(make_path);
use File::Spec;
use File::Temp qw(tempdir);
use JSON::PP;
use Wx;

my $program = abs_path('bin/martha');
my $workspace = tempdir('martha Project Space XXXXXXXX', TMPDIR => 1, CLEANUP => 1);
my $archive = File::Spec->catfile($workspace, 'demo.zip');
my $zip = Archive::Zip->new;
$zip->addString("package ImportProof; sub text { 'local module loaded' } 1;\n", 'demo/lib/ImportProof.pm');
$zip->addString("bundled resource\n", 'demo/share/message.txt');
$zip->addString("upstream makefile\n", 'demo/Makefile');
$zip->addString(<<'APP', 'demo/bin/proof.pl');
use strict;
use warnings;
use Wx::Perl::Packager;
use Wx;
use ImportProof;
use PAR;
my $data = PAR::read_file('share/message.txt') // die 'Missing packaged resource';
open my $marker, '>', $ARGV[0] or die $!;
print {$marker} ImportProof::text(), " edited=", ImportProof::edited(), "\n", $data;
close $marker or die $!;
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

my $strawberry = File::Spec->rel2abs('C:/martha-perl');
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
my $activation = "$strawberry/qa-import-activate.cmd";
open my $cmd, '>', $activation or die $!;
print {$cmd} "\@call \"$strawberry\\portableshell.bat\" /SETENV\n";
close $cmd or die $!;
$environment{activation} = $activation;
open my $manifest, '>', File::Spec->catfile($metadata, 'martha-environments.json') or die $!;
print {$manifest} encode_json({ schemaVersion => 1, environments => [\%environment] });
close $manifest or die $!;

my $exit = 1;
my $main_loop = \&Wx::App::MainLoop;
{
    no warnings 'redefine';
    *Wx::App::MainLoop = sub {
        my ($app) = @_;
        my $window = $app->GetTopWindow;
        my $timer = Wx::Timer->new($window);
        my $phase = 'open';
        Wx::Event::EVT_TIMER($window, $timer->GetId, sub {
            if ($phase eq 'open') {
                die 'Wrong selected environment' unless ($window->{_pcdem_environment_id} // '') eq $environment{id};
                $window->_apply_project_state({
                    version => 4, source_root => $root, source_origin => { sha256 => $result->{sha256} },
                    perl_script_path => File::Spec->catfile($root, 'bin', 'proof.pl'),
                    pcdem_environment_id => $environment{id},
                }, $project);
                die 'Could not save project' unless $window->_save_project_to_path($project);
                $window->start_new_project;
                $window->_apply_project_state(decode_json($window->_read_text_file($project)), $project);
                die 'Lost extracted root or source edit' unless $window->_project_root_path eq $root
                    && $window->_read_text_file($module) =~ /sub edited/;
                $window->run_pp_autolink;
                $phase = 'scan';
            } elsif ($phase eq 'scan' && $window->{txt_cmd_io}->GetValue =~ /\[done\] exit_code=(\d+)/) {
                die $window->{txt_cmd_io}->GetValue if $1;
                my $text = $window->_current_makefile_text;
                die "Missing lib or share: $text" unless $text =~ /-I "[^"]+\/lib"/
                    && $text =~ /--addfile "[^"]+share;share"/;
                die 'Could not write Makefile' unless $window->_write_makefile_file($makefile, $text);
                $window->{_makefile_saved_path} = $makefile;
                $window->run_makefile_file;
                $phase = 'build';
            } elsif ($phase eq 'build' && $window->{txt_cmd_io}->GetValue =~ /\[make done\] exit_code=(\d+)/) {
                die $window->{txt_cmd_io}->GetValue if $1;
                my ($exe) = $window->_resolve_exe_from_makefile($window->_current_makefile_text);
                die 'Build did not produce EXE' unless -f $exe;
                my $upstream = $window->_read_text_file(File::Spec->catfile($root, 'Makefile'));
                die 'Overwrote upstream Makefile' unless $upstream =~ /\Aupstream makefile\s*\z/;
                my $marker = File::Spec->catfile($workspace, 'result.txt');
                local $ENV{PATH} = "$ENV{SystemRoot}\\System32;$ENV{SystemRoot}";
                system { $exe } $exe, $marker;
                die 'EXE cannot read package resources' unless $window->_read_text_file($marker)
                    =~ /\Alocal module loaded edited=1\r?\nbundled resource\r?\n\z/;
                print "Imported source opened offline and packaged with $^X. Local code and share data loaded from the EXE.\n";
                $exit = 0;
                $timer->Stop;
                $window->Close;
            }
        });
        $timer->Start(100);
        $main_loop->($app);
    };
}
do $program;
die $@ if $@;
exit $exit;
