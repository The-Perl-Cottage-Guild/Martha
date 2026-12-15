use strict;
use warnings;
use Cwd qw(abs_path);
use File::Temp qw(tempdir);
use Test::More;
use Wx qw(wxEVT_COMMAND_BUTTON_CLICKED wxBITMAP_TYPE_PNG wxBITMAP_TYPE_ICO);
use App::Martha::IconAssets ();

my $script = abs_path(shift // 'bin/martha');
open my $fh, '<:raw', $script or die "$script: $!";
my $code = do { local $/; <$fh> };
close $fh;
$code =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/ or die 'Missing Martha entry point';
eval $code or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
$frame->{notebook_1}->SetSelection(2);
$frame->{inno_pages}->SetSelection(1);
$app->Yield;
my @called;
{
    no warnings 'redefine';
    local *MyFrame::_choose_branding_asset = sub { shift; push @called, [@_] };
    for my $key (qw(app_icon setup_icon start_icon desktop_icon)) {
        my $button = $frame->{"convert_$key"};
        ok($button && $button->GetLabel =~ /Convert to ICO/, "explicit control for $key");
        my $click = Wx::CommandEvent->new(wxEVT_COMMAND_BUTTON_CLICKED, $button->GetId);
        $click->SetEventObject($button);
        $button->GetEventHandler->ProcessEvent($click);
        is_deeply(pop @called, [$key,1], "conversion handler targets $key");
    }
}
my $root = tempdir(CLEANUP => 1);
my $source = "$root/input.png";
my $image = Wx::Image->new(64,32);
for my $y (0..31) {
    for my $x (0..63) {
        $image->SetRGB($x,$y,175,40,20);
    }
}
$image->SetAlpha(pack('C*',(255) x (64*32)));
ok($image->SaveFile($source,wxBITMAP_TYPE_PNG),'write source fixture');
my $loaded = Wx::Image->new($source,wxBITMAP_TYPE_PNG);
ok($loaded->IsOk,'decode PNG via actual wxPerl');
my $fit = MyFrame::_icon_layer($loaded,32,0);
is(unpack('C',substr($fit->[1],3,1)),0,'fit adds transparent margin');
is(unpack('C',substr($fit->[1],(16*32+16)*4+3,1)),255,'fit preserves center');
my $crop = MyFrame::_icon_layer($loaded,32,1);
is(unpack('C',substr($crop->[1],3,1)),255,'crop fills square');
my @layers = map { MyFrame::_icon_layer($loaded,$_,0) } App::Martha::IconAssets::layer_sizes();
my $ico = App::Martha::IconAssets::save_derivative($root,App::Martha::IconAssets::encode_ico(\@layers));
my $read = Wx::Icon->new($ico,wxBITMAP_TYPE_ICO);
ok($read->IsOk,'Windows wxPerl reads the generated multi-size icon');
ok(-f $source,'original survives');
$frame->Destroy;
done_testing;
