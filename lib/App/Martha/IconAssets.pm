package App::Martha::IconAssets;
use strict;
use warnings;
use File::Spec;
use File::Path qw(make_path);
use Digest::SHA qw(sha256_hex);
use App::Martha::FileOps ();
sub layer_sizes { (16,24,32,48,64,256) }
# A 32-bit DIB per ICO layer with bottom-up BGRA and an AND mask.
# Input is row-major straight RGBA, transparent pixels get mask bits.
sub encode_ico {
    my ($layers) = @_;
    die "No icon layers\n" unless @$layers;
    my ($directory,$payload) = ('','');
    my $offset = 6+16*@$layers;
    my %seen;
    for my $layer (@$layers) {
        my ($n,$rgba) = @$layer;
        die "Invalid icon layer\n" unless $n>=1 && $n<=256 && !$seen{$n}++ && length($rgba)==4*$n*$n;
        my ($xor,$and) = ('','');
        my $stride = int(($n+31)/32)*4;
        for my $y (reverse 0..$n-1) {
            my $mask = "\0"x$stride;
            for my $x (0..$n-1) {
                my ($r,$g,$b,$a) = unpack('C4',substr($rgba,4*($y*$n+$x),4));
                $xor .= pack('C4',$b,$g,$r,$a);
                if (!$a) { my $i=int($x/8); substr($mask,$i,1)=chr(ord(substr($mask,$i,1)) | (128>>($x%8))) }
            }
            $and .= $mask;
        }
        my $dib = pack('V3v2V6',40,$n,2*$n,1,32,0,length($xor)+length($and),0,0,0,0).$xor.$and;
        $directory .= pack('C4v2V2',$n%256,$n%256,0,0,1,32,length($dib),$offset);
        $offset += length($dib);
        $payload .= $dib;
    }
    return pack('v3',0,1,scalar @$layers).$directory.$payload;
}
sub save_derivative {
    my ($root,$bytes) = @_;
    return _save_artwork($root,$bytes,'icon','ico');
}

sub copy_artwork {
    my ($root,$source) = @_;
    my ($extension) = $source =~ /[.](ico|bmp|png)\z/i;
    die "Select an ICO, BMP or PNG artwork file.\n" unless $extension && -f $source;
    die "Artwork must be smaller than 32 MiB.\n" if -s $source > 32*1024*1024;
    my $bytes = App::Martha::FileOps::read_bytes($source);
    die "Artwork is empty.\n" unless length $bytes;
    return _save_artwork($root,$bytes,'artwork',lc $extension);
}

sub _save_artwork {
    my ($root,$bytes,$prefix,$extension) = @_;
    die "Choose a project folder first\n" unless -d $root;
    my $folder = File::Spec->catdir($root,'branding');
    die "Branding folder is a link\n" if -l $folder;
    make_path($folder) unless -d $folder;
    my $hash=sha256_hex($bytes);
    my $path=File::Spec->catfile($folder,"$prefix-$hash.$extension");
    die "Artwork destination is a link: $path\n" if -l $path;
    my $existing=App::Martha::FileOps::fingerprint($path);
    die "Artwork destination conflicts with existing content: $path\n" if length($existing) && $existing ne $hash;
    App::Martha::FileOps::write_bytes($path,$bytes,'') unless length $existing;
    return $path;
}
1;
