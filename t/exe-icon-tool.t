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

# Synthetic PE64 resource tree representing PAR's single named WINEXE group.
my $pe = "\0" x 1024;
substr($pe,0,2)='MZ';
substr($pe,60,4)=pack('V',64);
substr($pe,64,4)="PE\0\0";
substr($pe,70,2)=pack('v',1);
substr($pe,84,2)=pack('v',240);
substr($pe,88,2)=pack('v',0x20b);
substr($pe,88+60,4)=pack('V',512);
substr($pe,88+112+16,8)=pack('VV',0x1000,256);
my $section=88+240;
substr($pe,$section,8)=".rsrc\0\0\0";
substr($pe,$section+8,16)=pack('VVVV',512,0x1000,512,512);
my $base=512;
substr($pe,$base+12,4)=pack('vv',0,1);
substr($pe,$base+16,8)=pack('VV',14,0x80000020);
substr($pe,$base+32+12,4)=pack('vv',1,0);
substr($pe,$base+32+16,8)=pack('VV',0x80000060,0x80000040);
substr($pe,$base+96,14)=pack('v*',6,map {ord} split //,'WINEXE');
my $expect=$pe;
substr($expect,$base+32+12,8)=pack('vvV',0,1,1);
is(App::Martha::ExeIcon::_canonical_launcher_icon_group($pe),$expect,'named PAR group canonicalized without touching image data or section offsets');
is(App::Martha::ExeIcon::_canonical_launcher_icon_group($expect),$expect,'numeric group left unchanged');
my $other=$pe; substr($other,$base+96+2,2)=pack('v',ord('X'));
eval { App::Martha::ExeIcon::_canonical_launcher_icon_group($other) };
like($@,qr/Unrecognized named launcher icon group/,'unknown named group rejected rather than silently changing branding');
my $many=$pe; substr($many,$base+32+14,2)=pack('v',1);
eval { App::Martha::ExeIcon::_canonical_launcher_icon_group($many) };
like($@,qr/multiple named launcher icon groups/,'ambiguous launcher icon layout not modified');
done_testing;
