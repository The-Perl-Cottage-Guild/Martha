use strict;
use warnings;
use Test::More;
use Cwd qw(abs_path);
use File::Path qw(make_path);
use File::Spec;
use File::Temp qw(tempdir);
use App::Martha::Profiles ();

my $root = tempdir(CLEANUP => 1);
my $file = sub { File::Spec->catfile($root, @_) };
my $project = $file->('original', 'example.wxp');
make_path($file->('original', 'app'), $file->('moved', 'app'), $file->('c', 'bin'));
my $app = $file->('original', 'app', 'app.pl');
my $data = {
    version => 7, perl_script_path => $app,
    always_include => [$file->('original', 'app', 'local.dll')],
    makefile_saved_path => $file->('original', 'app', 'Martha.mk'),
    makefile_text => 'custom command', iss_saved_path => $file->('original', 'app', 'example.iss'),
    makefile_fields => {cbin => $file->('c','bin'), dist => $file->('original', 'app', 'dist')},
};
App::Martha::Profiles::encode_project_paths($data, $project, $file->('original', 'app'));
is($data->{source_root}, 'app', 'WXP anchors the source root next to itself');
is($data->{perl_script_path}, 'app.pl', 'entry is relative');
is($data->{makefile_fields}{dist}, 'dist', 'output directory is relative');
ok(!exists $data->{makefile_fields}{cbin}, 'compiler path stays on the developer machine');
my $loaded = App::Martha::Profiles::decode_project_paths($data, $file->('moved', 'example.wxp'));
is($loaded->{perl_script_path}, $file->('moved', 'app', 'app.pl'), 'entry resolves from moved project');
is($loaded->{always_include}[0], $file->('moved','app','local.dll'), 'project DLL follows the move');
is($loaded->{iss_saved_path}, $file->('moved','app','example.iss'), 'custom installer script follows the move');
is($loaded->{makefile_text}, 'custom command', 'custom build command survives');
is($loaded->{build_file_root}, $file->('original','app'), 'previous build location is available for review');
my $legacy = {version => 6, perl_script_path => $app};
is_deeply(App::Martha::Profiles::decode_project_paths($legacy, $project), $legacy, 'existing WXP paths are preserved');

my $pdl = {perlVersion => '5.42.3', architecture => 'MSWin32-x64', wxVersion => '3.011', pdlVersion => '2.101'};
my $fingerprint = App::Martha::Profiles::fingerprint($pdl);
ok(App::Martha::Profiles::matches_environment($fingerprint, $pdl), 'verified environment may be selected');
ok(!App::Martha::Profiles::matches_environment($fingerprint, {%$pdl, pdlVersion => ''}), 'regular Perl does not satisfy the PDL profile');
is_deeply(App::Martha::Profiles::read_fingerprint({perlVersion => '5.42.3', perl => ['untrusted']}),
    {perlVersion => '5.42.3'}, 'machine-specific fields are ignored in WXP requirements');

my $dll = $file->('c', 'bin', 'example.dll');
open my $out, '>', $dll or die $!;
close $out;
my $relative = File::Spec->catfile(qw(c bin example.dll));
my $expected = abs_path($dll);
if ($^O eq 'MSWin32') {
    require Win32;
    $expected = Win32::GetLongPathName($dll) || $expected;
    $expected =~ tr{\\}{/};
}
is_deeply([App::Martha::Profiles::dlls_for($root, $relative)], [$expected], 'profile resolves DLL to its long path');
eval { App::Martha::Profiles::dlls_for($root, File::Spec->catfile('..', 'other.dll')) };
like($@, qr/Invalid path/, 'profile cannot cross outside its Perl tree');
eval { App::Martha::Profiles::dlls_for($root, 'missing.dll') };
like($@, qr/Profile DLL is missing/, 'missing profile DLL is actionable');
is_deeply(App::Martha::Profiles::decode_profiles('[]'), [], 'empty preferences start without named profiles');
eval { App::Martha::Profiles::decode_profiles('[{"name":3}]') };
like($@, qr/settings were preserved/, 'invalid preferences are reported');
# Saving and reopening retains the canonical artifact identity, but moving a
# project invalidates the build record even when its relative name is identical.
my $base = $file->('original','app');
my $out_exe = File::Spec->catfile($base, 'Shift-Clock.exe');
open my $bin, '>', $out_exe or die $!;
print {$bin} "fixture";
close $bin;
my $key = App::Martha::Profiles::path_key($out_exe);
my $artifact = {version => 7, mode_artifacts => {
    map { $_ => {build => {exe => $key, hash => 'retained'}} } qw(release console)
}};
App::Martha::Profiles::encode_project_paths($artifact, $project, $base);
my $reopened = App::Martha::Profiles::decode_project_paths($artifact, $project);
for my $mode (qw(release console)) {
    is($reopened->{mode_artifacts}{$mode}{build}{exe}, $key, "$mode retains canonical EXE identity after reopening");
}
my $moved_project = App::Martha::Profiles::decode_project_paths($artifact, $file->('moved','example.wxp'));
ok(!$moved_project->{mode_artifacts}{release}{build}, 'true relocation discards retained EXE record');
if ($^O eq 'MSWin32') {
    my $native = uc $out_exe;
    $native =~ tr{/}{\\};
    is(App::Martha::Profiles::path_key($native), $key, 'Windows native case and slashes are equivalent');
}
done_testing;
