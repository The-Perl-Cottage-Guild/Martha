use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use App::Martha::IconAssets;
use App::Martha::FileOps;
my @layers=map { [$_,pack('C4',255,2,3,0)x($_*$_)] } App::Martha::IconAssets::layer_sizes();
my $bytes=App::Martha::IconAssets::encode_ico(\@layers);
is_deeply([unpack('v3',$bytes)],[0,1,6],'ICO header');
for my $i (0..$#layers) {
    my ($w,$h,undef,undef,$planes,$bpp,$length,$off)=unpack('C4v2V2',substr($bytes,6+16*$i,16));
    my $n=$layers[$i][0];
    is_deeply([$w||256,$h||256,$planes,$bpp],[$n,$n,1,32],"directory $n");
    is_deeply([unpack('V3',substr($bytes,$off,12))],[40,$n,2*$n],"DIB $n");
    is(substr($bytes,$off+40,4),pack('C4',3,2,255,0),'BGRA');
    is(ord(substr($bytes,$off+40+$n*$n*4,1)),255,'transparent AND mask');
    ok($off+$length<=length($bytes),'bounded layer');
}
my $root=tempdir(CLEANUP=>1);
my $file=App::Martha::IconAssets::save_derivative($root,$bytes);
is(App::Martha::FileOps::read_bytes($file),$bytes,'derivative bytes');
is(App::Martha::IconAssets::save_derivative($root,$bytes),$file,'reuse without overwrite');
my $target = tempdir(CLEANUP => 1);
my $copied = App::Martha::IconAssets::copy_artwork($target,$file);
is(App::Martha::FileOps::read_bytes($copied),$bytes,'portable copy preserves every frame');
is(App::Martha::IconAssets::copy_artwork($target,$file),$copied,'copy reuses identical artwork');
ok(-f $file,'copy leaves original in place');
done_testing;
