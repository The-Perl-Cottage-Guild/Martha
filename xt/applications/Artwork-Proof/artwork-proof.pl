#!/usr/bin/env perl
use strict;
use warnings;
use File::Basename qw(basename);
use List::Util qw(min max);
use POSIX qw(ceil);

# Artwork Proof. Single-file, read-only viewer for icons and installer artwork.
# All coordinates below are in the currently rotated image's coordinate system.
sub fit_size {
    my ($w, $h, $box_w, $box_h) = @_;
    my $s = min($box_w / $w, $box_h / $h);
    return (max(1, int($w * $s + .5)), max(1, int($h * $s + .5)));
}

# Crop to the viewport before enlarging. A 16x view of a large photograph
# allocates a cropped bitmap instead of a bitmap 256 times the original area.
sub viewport {
    my ($w, $h, $vw, $vh, $zoom, $cx, $cy) = @_;
    my $scale = $zoom || min($vw / $w, $vh / $h);
    my ($cw, $ch) = (min($w, ceil($vw / $scale)), min($h, ceil($vh / $scale)));
    my $left = max(0, min($w - $cw, int($cx - $cw/2 + .5)));
    my $top  = max(0, min($h - $ch, int($cy - $ch/2 + .5)));
    my ($dw, $dh) = map { max(1, int($_ * $scale + .5)) } ($cw, $ch);
    return { left => $left, top => $top, cw => $cw, ch => $ch, dw => $dw, dh => $dh,
             x => int(($vw - $dw)/2), y => int(($vh - $dh)/2), scale => $scale };
}

sub source_pixel {
    my ($v, $x, $y) = @_;
    $x -= $v->{x};
    $y -= $v->{y};
    return if $x < 0 || $y < 0 || $x >= $v->{dw} || $y >= $v->{dh};
    return ($v->{left} + int($x * $v->{cw}/$v->{dw}),
            $v->{top}  + int($y * $v->{ch}/$v->{dh}));
}

# A round sunset badge with translucent edges, gradient and fine linework.
# RGB and alpha are separate packed byte strings as expected by Wx::Image.
sub sample {
    my ($w, $h) = (320, 256);
    my ($rgb, $alpha) = ('', '');
    for my $y (0 .. $h-1) {
        for my $x (0 .. $w-1) {
            my $d = sqrt(($x-159.5)**2 + ($y-127.5)**2);
            my $a = int(max(0, min(255, (121 - $d) * 42.5)));
            my @color = (30 + $y*.78, 61 + $y*.44, 130 + $y*.12);
            @color = (255, 207, 94) if ($x-183)**2 + ($y-102)**2 < 44**2;
            @color = (32, 89, 106) if $y > 100 + .75*abs($x-114);
            @color = (23, 57, 79) if $y > 119 + .56*abs($x-207);
            @color = (18, 119 - ($y-164)*.48, 145) if $y > 164;
            @color = (154, 224, 219) if $y > 164 && ($y % 14) < 2
                                       && abs($x-176) < 65 - ($y-164)*.4;
            @color = (255, 255, 246) if $d > 108 && $d < 111;
            $rgb .= pack('C3', @color);
            $alpha .= pack('C', $a);
        }
    }
    return ($w, $h, $rgb, $alpha);
}

sub self_test {
    my $n = 0;
    my $check = sub {
        my ($ok, $message) = @_;
        die "not ok $message\n" unless $ok;
        print 'ok ', ++$n, " - $message\n";
    };
    $check->(join(',', fit_size(300, 100, 48, 48)) eq '48,16', 'landscape fits');
    $check->(join(',', fit_size(1, 900, 16, 16)) eq '1,16', 'thin images remain visible');
    my $v = viewport(600, 800, 400, 400, 0, 300, 400);
    $check->($v->{x} == 50 && $v->{y} == 0 && $v->{dw} == 300, 'fit centers portrait');
    $check->(join(',', source_pixel($v, 200, 200)) eq '300,400', 'pixel readout at center');
    my @outside = source_pixel($v, 350, 200);
    $check->(!@outside, 'skip matte outside image');
    $v = viewport(8000, 5000, 640, 480, 16, -50, 5060);
    $check->($v->{left} == 0 && $v->{top} == 4970, 'panning stops at edges');
    $check->($v->{cw} == 40 && $v->{ch} == 30, 'crop before enlargement');
    $check->(join(',', source_pixel($v, 639, 479)) eq '39,4999', 'last visible pixel');
    my ($w, $h, $rgb, $a) = sample();
    $check->(length($rgb) == $w*$h*3 && length($a) == $w*$h, 'valid image planes');
    $check->(ord(substr($a,0,1)) == 0 && ord(substr($a,128*$w+160,1)) == 255,
             'transparent margin and solid center');
    $check->(ord(substr($a,128*$w+278,1)) == 106, 'partial opacity at feathered edge');
    print "1..$n\n";
}

if (@ARGV && $ARGV[0] eq '--self-test') { self_test(); exit 0 }
my $smoke = @ARGV && $ARGV[0] eq '--smoke-test';
shift @ARGV if $smoke;
if (@ARGV && $ARGV[0] eq '--help') {
    print "perl artwork-proof.pl [file.png file.jpg ...] | --self-test | --smoke-test\n";
    exit 0;
}
require Wx;
require Wx::Event;
my $app = Wx::SimpleApp->new;
Wx::InitAllImageHandlers();
my $frame = Wx::Frame->new(undef, -1, 'Artwork Proof', [-1,-1], [980,700]);
$frame->SetMinSize([750, 440]);
$frame->CreateStatusBar(1);
my $panel = Wx::Panel->new($frame, -1);
my $layout = Wx::BoxSizer->new(Wx::wxVERTICAL());
my $tools = Wx::BoxSizer->new(Wx::wxHORIZONTAL());
my $info = Wx::StaticText->new($panel, -1, 'Preparing preview');
my $canvas = Wx::Panel->new($panel, -1);
my $proof = Wx::Panel->new($panel, -1, [-1,-1], [-1,112]);
$layout->Add($tools, 0, Wx::wxALL(), 8);
$layout->Add($info, 0, Wx::wxLEFT() | Wx::wxRIGHT() | Wx::wxBOTTOM(), 10);
$layout->Add($canvas, 1, Wx::wxEXPAND());
$layout->Add($proof, 0, Wx::wxEXPAND());
$panel->SetSizer($layout);
my ($image, $name, $rotation, $zoom, $cx, $cy, $view, $bitmap, $key, $drag);
my (@files, $index, @proofs);
my $paints = 0;
my $matte = 0;
my @sizes = (16, 24, 32, 48, 64);
my $hint = 'Drag to pan a magnified image. Move over a pixel to inspect its colour and opacity.';
my %button;
my %brush = map { $_ => Wx::Brush->new(Wx::Colour->new($_, $_, $_), Wx::wxBRUSHSTYLE_SOLID()) }
            (38, 200, 238, 255);

sub mat {
    my ($dc, $x, $y, $w, $h, $step) = @_;
    $dc->SetPen(Wx::wxTRANSPARENT_PEN());
    $dc->SetBrush($brush{(238,255,38)[$matte]});
    $dc->DrawRectangle($x,$y,$w,$h);
    return if $matte;
    $dc->SetBrush($brush{200});
    my $odd = 0;
    for (my $j = 0; $j < $h; $j += $step) {
        for (my $i = $odd*$step; $i < $w; $i += 2*$step) {
            $dc->DrawRectangle($x+$i, $y+$j, min($step,$w-$i), min($step,$h-$j));
        }
        $odd = !$odd;
    }
}

sub scaled {
    my ($img,$w,$h) = @_;
    return Wx::Bitmap->new($img) if $img->GetWidth == $w && $img->GetHeight == $h;
    return Wx::Bitmap->new($img->Scale($w,$h,Wx::wxIMAGE_QUALITY_HIGH()));
}

sub refresh_main {
    return unless $image;
    my ($vw,$vh) = $canvas->GetClientSizeWH;
    return if $vw < 1 || $vh < 1;
    my ($w,$h) = ($image->GetWidth, $image->GetHeight);
    $view = viewport($w,$h,$vw,$vh,$zoom,$cx,$cy);
    my $k = join ',', @{$view}{qw(left top cw ch dw dh)};
    if (!defined($key) || $k ne $key) {
        my $crop = ($view->{cw} == $w && $view->{ch} == $h) ? $image
                 : $image->GetSubImage(Wx::Rect->new(@{$view}{qw(left top cw ch)}));
        $bitmap = scaled($crop,@{$view}{qw(dw dh)});
        $key = $k;
    }
    my $alpha = $image->HasAlpha ? 'Alpha channel' : $image->HasMask ? 'Mask' : 'Opaque';
    my $count = @files ? sprintf('%d of %d', $index+1, scalar @files) : 'Sample';
    $info->SetLabel(sprintf('%s   |   %d x %d px   |   %s   |   %d degrees   |   %s%.1f%%   |   %s',
        $count,$w,$h,$alpha,$rotation, $zoom ? '' : 'Fit ', 100*$view->{scale},
        ('Checkerboard','White','Dark')[$matte]));
    $canvas->Refresh(0);
}

sub reset_image {
    undef $key;
    undef $drag;
    $zoom = 0;
    my ($w,$h) = ($image->GetWidth,$image->GetHeight);
    ($cx,$cy) = ($w/2, $h/2);
    @proofs = map { scaled($image,fit_size($w,$h,$_,$_)) } @sizes;
    $frame->SetTitle("$name - Artwork Proof");
    $frame->SetStatusText($hint);
    $button{$_}->Enable(scalar(@files) > 1 ? 1 : 0) for qw(prev next);
    refresh_main();
    $proof->Refresh(0);
}

sub show_sample {
    @files = ();
    $rotation = 0;
    $name = 'Sunset badge';
    my ($w, $h, $pixels, $alpha) = sample();
    $image = Wx::Image->new($w,$h,$pixels);
    $image->SetAlpha($alpha);
    reset_image();
}

sub load_at {
    my ($list,$new) = @_;
    return unless @$list;
    $new %= scalar @$list;
    my $path = $list->[$new];
    my $candidate = eval { Wx::Image->new($path, Wx::wxBITMAP_TYPE_ANY()) };
    unless ($candidate && $candidate->IsOk) {
        Wx::MessageBox("Cannot open $path\nChoose a readable PNG, JPEG or BMP image.",
            'Artwork Proof', Wx::wxOK() | Wx::wxICON_ERROR(), $frame);
        return;
    }
    $image = $candidate;
    @files = @$list;
    $index = $new;
    $name = basename($path);
    $rotation = 0;
    reset_image();
}

sub choose_images {
    my $dlg = Wx::FileDialog->new($frame,'Select one or more images','','',
       'Images (*.png;*.jpg;*.jpeg;*.bmp)|*.png;*.jpg;*.jpeg;*.bmp|All files (*.*)|*.*',
       Wx::wxFD_OPEN() | Wx::wxFD_FILE_MUST_EXIST() | Wx::wxFD_MULTIPLE());
    my @paths;
    @paths = $dlg->GetPaths if $dlg->ShowModal == Wx::wxID_OK();
    $dlg->Destroy;
    load_at(\@paths,0) if @paths;
}

sub magnify {
    my ($factor) = @_;
    return unless $view;
    $zoom = defined($factor) ? min(16,max(.01,$view->{scale} * $factor)) : 1;
    refresh_main();
}

sub rotate {
    $image = $image->Rotate90(1);
    $rotation = ($rotation + 90) % 360;
    reset_image();
}

sub change_matte {
    $matte = ($matte + 1) % 3;
    refresh_main();
    $proof->Refresh(0);
}

for my $action (
    [open => '&Open...', 'Select one or several pictures', \&choose_images],
    [prev => '&Previous', 'Previous selected image', sub { load_at(\@files,$index-1) }],
    [next => '&Next', 'Next selected image', sub { load_at(\@files,$index+1) }],
    [fit  => '&Fit', 'Fit the whole image', sub { $zoom = 0; refresh_main() }],
    [real => '&100%', 'One screen pixel per image pixel', sub { magnify(undef) }],
    [out  => 'Zoom -', 'Zoom out', sub { magnify(.5) }],
    [in   => 'Zoom +', 'Zoom in', sub { magnify(2) }],
    [turn => '&Rotate', 'Rotate the preview 90 degrees clockwise', \&rotate],
    [mat  => '&Matte', 'Cycle through checkerboard, white and dark backgrounds', \&change_matte],
) {
    my ($id,$label,$tip,$cb) = @$action;
    my $b = $button{$id} = Wx::Button->new($panel,-1,$label,[-1,-1],[-1,-1],Wx::wxBU_EXACTFIT());
    $b->SetToolTip($tip);
    $tools->Add($b,0,Wx::wxRIGHT(),5);
    Wx::Event::EVT_BUTTON($panel,$b->GetId,$cb);
}

my $bar = Wx::MenuBar->new;
my $menu = Wx::Menu->new;
for my $item ([2101,"&Open images...\tCtrl+O",\&choose_images],
              [2102,"Show sample\tCtrl+T",\&show_sample],
              [2103,"E&xit\tCtrl+Q",sub { $frame->Close }]) {
    $menu->Append($item->[0],$item->[1]);
    Wx::Event::EVT_MENU($frame,$item->[0],$item->[2]);
}
$bar->Append($menu,'&File');
$frame->SetMenuBar($bar);

Wx::Event::EVT_PAINT($canvas,sub {
    my $dc = Wx::PaintDC->new($canvas);
    $dc->SetBackground($brush{38});
    $dc->Clear;
    return unless $view && $bitmap;
    mat($dc, @{$view}{qw(x y dw dh)},16) if $image->HasAlpha || $image->HasMask;
    $dc->DrawBitmap($bitmap,$view->{x},$view->{y},1);
    $paints++;
});
Wx::Event::EVT_PAINT($proof,sub {
    my $dc = Wx::PaintDC->new($proof);
    $dc->SetBackground($brush{255});
    $dc->Clear;
    $dc->SetTextForeground(Wx::Colour->new(35,47,61));
    $dc->DrawText('Icon sizes',12,12);
    $dc->DrawText('Fit with padding',12,36);
    for my $i (0 .. $#proofs) {
        my ($s,$bmp) = ($sizes[$i],$proofs[$i]);
        my ($x,$y) = (200+92*$i,42);
        mat($dc,$x-$s/2,$y-$s/2,$s,$s,6);
        $dc->DrawBitmap($bmp,$x-int($bmp->GetWidth/2),$y-int($bmp->GetHeight/2),1);
        $dc->DrawText("$s px",$x-18,79);
    }
});
Wx::Event::EVT_SIZE($canvas,sub { $_[1]->Skip; refresh_main() });
Wx::Event::EVT_LEFT_DOWN($canvas,sub {
    my $e = $_[1];
    return unless $view;
    $drag = [$e->GetX,$e->GetY,$view->{left}+$view->{cw}/2,$view->{top}+$view->{ch}/2];
});
Wx::Event::EVT_LEFT_UP($canvas,sub { undef $drag });
Wx::Event::EVT_MOTION($canvas,sub {
    my $e = $_[1];
    return unless $view;
    if ($drag && $e->LeftIsDown && $zoom) {
        $cx = $drag->[2] + ($drag->[0] - $e->GetX)/$zoom;
        $cy = $drag->[3] + ($drag->[1] - $e->GetY)/$zoom;
        refresh_main();
    }
    my ($x,$y) = source_pixel($view,$e->GetX,$e->GetY);
    if (defined $x) {
        my $a = $image->HasAlpha ? $image->GetAlpha($x,$y) : $image->IsTransparent($x,$y) ? 0 : 255;
        $frame->SetStatusText(sprintf('Pixel (%d, %d)    #%02X%02X%02X    Alpha %d / 255',
            $x,$y,$image->GetRed($x,$y),$image->GetGreen($x,$y),$image->GetBlue($x,$y),$a));
    } else { $frame->SetStatusText($hint) }
});
$panel->Layout;
$frame->Centre;
$frame->Show(1);
if (@ARGV && !$smoke) { load_at(\@ARGV,0) }
show_sample() unless $image;

my ($timer,$smoke_ok);
if ($smoke) {
    $timer = Wx::Timer->new($frame,2190);
    my ($step,$before) = (0,0);
    Wx::Event::EVT_TIMER($frame,2190,sub {
        if (!$step++) {
            $before = $paints;
            rotate();
            change_matte();
            magnify(undef);
            return;
        }
        $timer->Stop;
        $smoke_ok = $before && $paints > $before && $image->HasAlpha
                 && $image->GetWidth == 256 && $image->GetHeight == 320
                 && @proofs == 5 && $view->{scale} == 1;
        $frame->Close;
    });
    $timer->Start(600);
}
$app->MainLoop;
if ($smoke) {
    die "Artwork Proof GUI smoke test failed\n" unless $smoke_ok;
    print "Artwork Proof GUI smoke test passed\n";
}
