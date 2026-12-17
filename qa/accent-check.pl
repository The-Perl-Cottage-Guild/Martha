use strict;
use warnings;
use Test::More;
use Wx;

my $installed = shift or die 'Expected installed Martha script';
open my $file, '<', $installed or die $!;
my $gui = do { local $/; <$file> };
die 'Missing app entry point' unless $gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/;
eval $gui or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
$frame->Show(1);
if ($^O ne 'MSWin32') {
    # GTK uses larger text/input metrics. Windows uses its real default size.
    $frame->SetSize(Wx::Size->new(1250, 1000));
}
$frame->Layout;
$app->Yield;

sub check_border {
    my ($owner, $name) = @_;
    $owner->Layout;
    my %parts = map { $_->GetName => $_ }
        grep { $_->GetName =~ /^Martha accent / } $owner->GetChildren;
    is(scalar(keys %parts), 4, "$name has one four-sided inner border");
    my ($width, $height) = $owner->GetClientSizeWH;
    my %expected;
    my $top = $parts{'Martha accent top'};
    my (undef, $thickness) = $top->GetSizeWH;
    cmp_ok($thickness, '>=', 2, "$name accent is visible");
    cmp_ok($thickness, '<=', 8, "$name accent remains restrained");
    %expected = (
        top    => [0, 0, $width, $thickness],
        bottom => [0, $height-$thickness, $width, $thickness],
        left   => [0, $thickness, $thickness, $height-2*$thickness],
        right  => [$width-$thickness, $thickness, $thickness, $height-2*$thickness],
    );
    for my $side (qw(top left right bottom)) {
        my $strip = $parts{"Martha accent $side"};
        my $color = $strip->GetBackgroundColour;
        is_deeply([$color->Red, $color->Green, $color->Blue], [183,164,116], "$name $side uses muted gold");
        is_deeply([$strip->GetPositionXY, $strip->GetSizeWH], $expected{$side},
            "$name $side fits the client edge");
        ok(!$strip->IsEnabled, "$name $side is non-interactive");
    }
}
sub capture {
    my ($window, $path) = @_;
    return unless $path;
    $window->Show(1);
    $window->Raise;
    $window->Update;
    $app->Yield;
    my ($x,$y) = $window->GetScreenPositionXY;
    my ($w,$h) = $window->GetSizeWH;
    my $bitmap = Wx::Bitmap->new($w,$h);
    {
        my $memory = Wx::MemoryDC->new;
        $memory->SelectObject($bitmap);
        ok($memory->Blit(0,0,$w,$h,Wx::ScreenDC->new,$x,$y), 'capture native GUI');
    }
    ok($bitmap->SaveFile($path,Wx::wxBITMAP_TYPE_PNG()), "save $path");
}
check_border($frame->{panel_1}, 'main notebook');
for my $page (qw(general_config_tab makefile_tab inno_container inno_setup_tab branding_tab)) {
    my @accents = grep { $_->GetName =~ /^Martha accent / } $frame->{$page}->GetChildren;
    is(scalar @accents, 0, "$page inherits the outer border without adding duplicate accents");
}
capture($frame, $ENV{MARTHA_ACCENT_SCREENSHOT});
my ($w,$h) = $frame->GetSizeWH;
$frame->SetSize(Wx::Size->new($w-80, $h-40));
$app->Yield;
check_border($frame->{panel_1}, 'resized main notebook');
$frame->SetSize(Wx::Size->new($w,$h));
$app->Yield;

{
    no warnings 'redefine';
    my $native_modal = Wx::Dialog->can('ShowModal');
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        my $name = $dialog->GetTitle;
        $dialog->Layout;
        check_border($dialog, $name);
        if ($name eq 'About Martha' && $ENV{MARTHA_ACCENT_DIALOG_SCREENSHOT}) {
            my $timer = Wx::Timer->new($dialog);
            Wx::Event::EVT_TIMER($dialog, $timer, sub {
                capture($dialog, $ENV{MARTHA_ACCENT_DIALOG_SCREENSHOT});
                $dialog->EndModal(Wx::wxID_CANCEL());
            });
            $timer->Start(300, 1);
            my $result = $native_modal->($dialog);
            $timer->Stop;
            return $result;
        }
        return Wx::wxID_CANCEL();
    };
    $frame->show_license_dialog;
    $frame->show_preferences;
    MyFrame::_message_box('Keep native buttons and text.', 'Martha accent test', Wx::wxOK(), $frame);
}
$frame->Destroy;
done_testing;
