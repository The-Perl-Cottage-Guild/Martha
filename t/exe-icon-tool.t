use strict;
use warnings;
use Test::More;
use File::Spec;
use File::Temp qw(tempdir);
use App::Martha::ExeIcon;
use App::Martha::FileOps;
use HTTP::Tiny;
my $root = tempdir(CLEANUP=>1);
my $path = File::Spec->catfile($root,'tools','rcedit.exe');
ok(!App::Martha::ExeIcon::verified_editor($path),'missing executable cannot be treated as verified');
like(App::Martha::ExeIcon::RCEDIT_SHA256(),qr/\A[0-9a-f]{64}\z/,'pinned artifact digest');
{
    no warnings 'redefine';
    local *HTTP::Tiny::get = sub { return { success=>1, content=>'not the official executable' } };
    eval { App::Martha::ExeIcon::download_editor($path) };
    like($@,qr/checksum verification failed/,'incorrect download blocked');
    ok(!-e $path,'unverified executable was never written');
}
{
    no warnings 'redefine';
    local *HTTP::Tiny::get = sub { return { status=>302, headers=>{location=>'http://example.org/wrong.exe'} } };
    eval { App::Martha::ExeIcon::download_editor($path) };
    like($@,qr/redirect was not HTTPS/,'insecure redirect rejected');
    ok(!-e $path,'insecure download never installed');
}
my $bundled = App::Martha::ExeIcon::bundled_editor();
ok(-f $bundled,'bundled rcedit available without network');
ok(App::Martha::ExeIcon::verified_editor($bundled),'bundled editor verified');

done_testing;
