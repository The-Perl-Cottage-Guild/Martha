use strict;
use warnings;
use Test::More;
use File::Spec;
use File::Temp qw(tempdir);
use File::Path qw(make_path);
use File::Copy qw(copy);
use File::ShareDir ();
use App::Martha;

my $parent = tempdir(CLEANUP => 1);
# Exercise the actual File::ShareDir lookup in both checkout and dist tests.
# Stage only the checked-in templates, never depend on an older installed Martha.
my $share_root = File::Spec->catdir($parent, 'testlib');
my $roundtrip = File::Spec->catdir($share_root, qw(auto share dist App-Martha roundtrip));
make_path($roundtrip);
for my $name (qw(demo.wxg DemoFrame.pm app.pl)) {
    copy(File::Spec->catfile('share','roundtrip',$name), File::Spec->catfile($roundtrip,$name)) or die $!;
}
local @INC = ($share_root, @INC);
my $project = File::Spec->catdir($parent, 'GUI example');
is(App::Martha::create_example($project), $project, 'create working copy');
for my $name (qw(demo.wxg DemoFrame.pm app.pl)) {
    ok(-s File::Spec->catfile($project, $name), "copied $name");
}
my $app = File::Spec->catfile($project, 'app.pl');
open my $out, '>>', $app or die $!;
print {$out} "# developer edit\n";
close $out or die $!;
my $size = -s $app;
eval { App::Martha::create_example($project) };
like($@, qr/Cannot create new example directory/, 'refuse existing project');
is(-s $app, $size, 'preserve developer edit');
done_testing;
