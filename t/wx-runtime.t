use strict;
use warnings;
use File::Path qw(make_path);
use File::Spec;
use File::Temp qw(tempdir);
use Test::More;
use App::Martha::WxRuntime;
my $root = tempdir('test wx runtime XXXX', TMPDIR => 1, CLEANUP => 1);
my $toolchain = File::Spec->catdir($root, qw(c bin));
make_path($toolchain);
my @dlls = map { File::Spec->catfile($toolchain, $_) } qw(Wx.xs.dll wxbase331u_gcc_custom.dll wxmsw331u_core_gcc_custom.dll wxbase32u_gcc_custom.dll wxmsw32u_core_gcc_custom.dll);
for my $path (@dlls) { open my $fh, '>', $path or die $!; close $fh }
my $wx = {runtimeFiles => [{ path => $dlls[0] }]};
my $env = {root => $root, nativeModules => {Wx => $wx}, observation => {wxWidgetsVersion => '3.3.1'}};
my $within = sub {
    my ($directory, $file) = @_;
    my $relative = File::Spec->abs2rel($file, $directory);
    return !File::Spec->file_name_is_absolute($relative) && $relative !~ m{\A\.\.(?:[/\\]|\z)};
};
my ($found, $missing) = App::Martha::WxRuntime::resolve($env, $toolchain, $within);
is_deeply($found, [@dlls[0..2]], 'Binding-only metadata selects matching 3.3.1 base and core');
is_deeply($missing, [], 'Required files present');
delete $env->{observation};
($found, $missing) = App::Martha::WxRuntime::resolve($env, $toolchain, $within);
is_deeply($missing, ['matching base and core'], 'Ambiguous versions require an observation');
$env->{observation}{wxWidgetsVersion} = '3.3.1';
unlink $dlls[2] or die $!;
($found, $missing) = App::Martha::WxRuntime::resolve($env, $toolchain, $within);
is_deeply($missing, ['matching base and core'], 'Missing 3.3.1 core never falls back to another version');
my $private = File::Spec->catdir($root, qw(perl site lib Alien wxWidgets msw_3_3_1 lib gcc_dll));
make_path($private);
my @private_dlls = map { File::Spec->catfile($private, $_) }
    qw(wxbase331u_gcc_custom.dll wxmsw331u_core_gcc_custom.dll);
unlink $dlls[1] or die $!;
for my $path (@private_dlls) { open my $fh, '>', $path or die $!; close $fh }
($found, $missing) = App::Martha::WxRuntime::resolve($env, $toolchain, $within);
is_deeply([map { File::Spec->canonpath($_) } @$found], [$dlls[0], @private_dlls],
    'Find matching DLLs in the private Alien toolkit tree');
is_deeply($missing, [], 'Private toolkit resolves the requested version');
$env->{standalone} = 1;
unlink $dlls[0] or die $!;
($found, $missing) = App::Martha::WxRuntime::resolve($env, $toolchain, $within);
is_deeply($found, [], 'Toolkit files alone do not establish the standalone Wx binding');
is_deeply($missing, ['Wx.xs.dll'], 'Standalone build reports a missing Wx binding');
done_testing;
