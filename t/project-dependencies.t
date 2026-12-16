use strict;
use warnings;
use Test::More;
use File::Path qw(make_path);
use File::Spec;
use Cwd qw(abs_path);
use File::Temp qw(tempdir);
use JSON::PP;
use App::Martha::Dependencies ();

my $dir = tempdir(CLEANUP => 1);
sub write_file {
    my ($name, $text) = @_;
    my $path = File::Spec->catfile($dir, split m{/}, $name);
    open my $fh, '>', $path or die $!;
    print {$fh} $text or die $!;
    close $fh or die $!;
    return $path;
}
make_path(File::Spec->catdir($dir, 'lib'), File::Spec->catdir($dir, 'isolated', 'PDL'));
my $entry = write_file('app.pl', "use PDL::NetCDF;\nuse Util::H2O::More;\nuse LocalProject;\n");
write_file('lib/LocalProject.pm', "package LocalProject;\nuse HTTP::Tiny;\n1;\n");
my ($requirements, $local, $origins) = App::Martha::Dependencies::requirements($dir, $entry);
ok(exists $requirements->{PDL}, 'PDL add-on implies base PDL');
ok(exists $requirements->{'PDL::NetCDF'} && exists $requirements->{'Util::H2O::More'}, 'both independent NHC imports found');
ok(exists $requirements->{'HTTP::Tiny'} && !exists $requirements->{LocalProject}, 'scan project modules without installing them');
is(abs_path($local->[0]{path}), abs_path(File::Spec->catfile($dir, 'lib', 'LocalProject.pm')), 'local dependency reports its installed path');
like($origins->{'HTTP::Tiny'}[0]{required_by}, qr/LocalProject\.pm\z/, 'dependency points to the file that uses it');
is($origins->{'HTTP::Tiny'}[0]{method}, 'Perl source scan', 'records the discovery method');
is($origins->{PDL}[0]{required_by}, 'PDL::NetCDF', 'PDL compatibility rule names the add-on that requires it');


make_path(map { File::Spec->catdir($dir, split m{/}, $_) }
    qw(dev/stable/bin dev/stable/lib dev/other/lib));
my $nested = write_file('dev/stable/bin/kephra', "use Kephra;\n");
write_file('dev/stable/lib/Kephra.pm', "package Kephra;\nuse External::KephraDependency;\n1;\n");
write_file('dev/other/lib/Kephra.pm', "package Kephra;\nuse Wrong::OtherBranch;\n1;\n");
my ($nested_requirements, $nested_local) = App::Martha::Dependencies::requirements($dir, $nested);
ok(!exists($nested_requirements->{Kephra}) && exists($nested_requirements->{'External::KephraDependency'}),
    'nested launcher scans its local module and keeps the external requirement');
ok(!exists $nested_requirements->{'Wrong::OtherBranch'}, 'ignore sibling distribution');
is_deeply([map { [$_->{module}, $_->{state}] } @$nested_local], [['Kephra', 'Included in project']],
    'report Kephra as part of the current project');

my $probe = write_file('probe.pl', App::Martha::Dependencies::probe_source());
my $input = write_file('input.json', encode_json({ PDL => 0, 'PDL::NetCDF' => 0, 'Missing::MarthaTest' => 0 }));
my $output = File::Spec->catfile($dir, 'output.json');
my $fake = File::Spec->catdir($dir, 'isolated');
write_file('isolated/PDL.pm', "die \"broken PDL in probe fixture\\n\";");
sub states {
    system($^X, "-I$fake", $probe, $input, $output) == 0 or die "Probe failed: $?";
    open my $fh, '<', $output or die $!;
    return { map { $_->{module} => $_->{state} } @{decode_json(do { local $/; <$fh> })} };
}
is_deeply(states(), { PDL => 'Load failed', 'PDL::NetCDF' => 'Needs working PDL', 'Missing::MarthaTest' => 'Missing' },
    'broken PDL is a blocker while independent modules still get checked');
write_file('isolated/PDL.pm', 'package PDL; our $VERSION = 2; sub import { *main::pdl = sub { bless {}, __PACKAGE__ } } sub sum { 6 } 1;');
write_file('isolated/PDL/NetCDF.pm', "die \"Can't locate PDL/NetCDF.pm in \\\@INC\\n\";");
is_deeply(states(), { PDL => 'Ready', 'PDL::NetCDF' => 'Missing', 'Missing::MarthaTest' => 'Missing' },
    'working PDL leaves the NetCDF add-on eligible for repair');
make_path(File::Spec->catdir($fake, 'Wx'));
write_file('isolated/Wx.pm', 'package Wx; our $VERSION = "3.011"; 1;');
write_file('isolated/Wx/DND.pm', 'package Wx::TextDropTarget; sub new { bless {}, shift } 1;');
write_file('input.json', encode_json({'Wx::TextDropTarget' => 0}));
is_deeply(states(), {'Wx::TextDropTarget' => 'Ready'}, 'embedded DND class uses the installed wxPerl');
write_file('isolated/Wx/DND.pm', 'die "broken DND fixture";');
is_deeply(states(), {'Wx::TextDropTarget' => 'Load failed'}, 'broken DND is reported as a runtime error');

make_path(File::Spec->catdir($dir, 'fake-config'));
write_file('fake-config/MarthaInstallConfig.pm', <<'CONFIG');
package MarthaInstallConfig;
use Config ();
use Errno ();
my %test_config = %Config::Config;
delete @test_config{qw(installsitelib installsitearch installsitebin installsitescript)};
{
    no warnings 'redefine';
    *Config::Config = \%test_config;
}
1;
CONFIG
my $launcher = write_file('install.pl', App::Martha::Dependencies::installer_source());
my $cpanm = write_file('fake-cpanm.pl', <<'CPANM');
use JSON::PP;
open my $log, '>>', 'cpanm-args.jsonl' or die $!;
print {$log} encode_json(\@ARGV), "\n";
close $log;
CPANM
write_file('install-options.json', encode_json({
    install => 1, reinstall => ['PDL::NetCDF~>= 4.26, < 5'],
    verbose => 1, notest => 1,
}));
local $ENV{PERL_CPANM_HOME} = $dir;
my $config_dir = File::Spec->catdir($dir, 'fake-config');
sub run_install {
    unlink File::Spec->catfile($dir, 'cpanm-args.jsonl');
    is(system($^X, "-I$config_dir", "-MMarthaInstallConfig", $launcher, $cpanm), 0, 'installer launcher completed');
    open my $log, '<', File::Spec->catfile($dir, 'cpanm-args.jsonl') or die $!;
    return [map { decode_json($_) } <$log>];
}
is_deeply(run_install(), [
    ['--version'],
    ['--verbose', '--notest', '--installdeps', '.'],
    ['--verbose', '--notest', '--reinstall', 'PDL::NetCDF~>= 4.26, < 5'],
], 'flags reach cpanm and reinstall is limited to the named ready module');
write_file('install-options.json', encode_json({
    install => 1, reinstall => [], verbose => 0, notest => 0,
}));
is_deeply(run_install(), [['--version'], ['--installdeps', '.']],
    'unchecked options preserve tests and do not reinstall');
is_deeply([App::Martha::Dependencies::automatic_packaging_modules([])], [],
    'no unrelated automatic inclusions');
is_deeply([App::Martha::Dependencies::automatic_packaging_modules([{module => 'HTTP::Tiny'}])], [],
    'normal dependencies do not force UNIVERSAL');
is_deeply([App::Martha::Dependencies::automatic_packaging_modules([{module => 'UNIVERSAL::require'}])], ['UNIVERSAL'],
    'direct UNIVERSAL::require explicitly includes UNIVERSAL');
is_deeply([App::Martha::Dependencies::automatic_packaging_modules([{module => 'UNIVERSAL'}])], ['UNIVERSAL'],
    'direct UNIVERSAL dependency explicitly includes UNIVERSAL');
is_deeply([App::Martha::Dependencies::automatic_packaging_modules([{module => 'Wx::Demo',
    observedPerl => [{ module_file => 'UNIVERSAL/require.pm' }, { module_file => 'UNIVERSAL.pm' }]}])], ['UNIVERSAL'],
    'transitive observed requirement explicitly includes UNIVERSAL once');
is_deeply([App::Martha::Dependencies::automatic_packaging_modules([{module => 'Wx::Demo',
    observedPerl => [{ module_file => 'UNIVERSAL\\require.pm' }]}])], ['UNIVERSAL'],
    'Windows module path spelling accepted');


# Inline base classes may already exist in the compiled file. Keep actual
# installed modules, explicit require/parent, and forced modules mandatory.
my $inline_entry = write_file('inherit.pl', <<'PERL');
package MarthaTest::LocalBase;
sub method { 1 }
package MarthaTest::Child;
use base qw(MarthaTest::LocalBase MarthaTest::External);
package MarthaTest::Explicit;
sub method { 1 }
package MarthaTest::Requires;
use base qw(MarthaTest::Explicit);
require MarthaTest::Explicit;
package MarthaTest::Parent;
sub method { 1 }
package MarthaTest::ParentChild;
use parent qw(MarthaTest::Parent);
package MarthaTest::ForwardChild;
use base qw(MarthaTest::Forward);
package MarthaTest::Forward;
sub method { 1 }
PERL
my ($named, undef, undef, undef, $fallback) =
    App::Martha::Dependencies::requirements($dir, $inline_entry);
is_deeply([sort keys %$fallback], ['MarthaTest::LocalBase'],
    'only earlier same-file literal base inheritance allows fallback');
ok(exists $named->{'MarthaTest::LocalBase'} && exists $named->{'MarthaTest::External'},
    'all dependencies remain in the selected Perl probe');
ok(exists $named->{'MarthaTest::Explicit'} && exists $named->{'MarthaTest::Parent'}
    && exists $named->{'MarthaTest::Forward'}, 'explicit imports and forward classes remain required');
is(abs_path($fallback->{'MarthaTest::LocalBase'}), abs_path($inline_entry),
    'inline origin identifies its real source file');
my (undef,undef,undef,undef,$forced_fallback) =
    App::Martha::Dependencies::requirements($dir, $inline_entry, 'MarthaTest::LocalBase');
is_deeply($forced_fallback, {}, 'force inclusion requires a real module');
my @inline_checks = (
    { module=>'MarthaTest::LocalBase', required=>'0', state=>'Missing' },
    { module=>'MarthaTest::LocalBase', required=>'0', state=>'Ready', path=>'real.pm' },
    { module=>'MarthaTest::LocalBase', required=>'0', state=>'Load failed' },
    { module=>'MarthaTest::LocalBase', required=>'0', state=>'Missing', path=>'broken.pm' },
    { module=>'MarthaTest::LocalBase', required=>'1.2', state=>'Missing' },
    { module=>'MarthaTest::External', required=>'0', state=>'Missing' },
);
App::Martha::Dependencies::apply_inline_fallbacks(\@inline_checks,$fallback);
is_deeply([map { $_->{state} } @inline_checks],
    ['Included in project','Ready','Load failed','Missing','Missing','Missing'],
    'fallback applies only to actual missing unversioned same-file bases');
is($inline_checks[0]{resolution}, 'Project file (same-file inheritance)',
    'provenance explains the fallback');
is($inline_checks[1]{path},'real.pm','installed provider takes precedence');

done_testing;
