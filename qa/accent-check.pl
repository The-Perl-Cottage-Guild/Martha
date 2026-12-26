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
sub check_tabs {
    my ($book, $name, @labels) = @_;
    is($book->GetPageCount, scalar(@labels), "$name retains every native tab");
    my $basefont = Wx::SystemSettings::GetFont(Wx::wxSYS_DEFAULT_GUI_FONT());
    my $font = $book->GetFont;
    is($font->GetWeight, Wx::wxFONTWEIGHT_BOLD(), "$name captions are bold");
    is($font->GetPointSize, $basefont->GetPointSize+1, "$name captions are one point larger");
    my $images = $book->GetImageList;
    ok($images && $images->GetImageCount == @labels, "$name has one matching glyph per tab");
    for my $i (0 .. $#labels) {
        like($book->GetPageText($i), $labels[$i], "$name tab $i retains its label");
        is($book->GetPageImage($i), $i, "$name tab $i has its assigned glyph");
        cmp_ok($book->GetPage($i)->GetFont->GetPointSize, '<', $font->GetPointSize,
            "$name tab $i content retains the ordinary font size");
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
if ($^O eq 'MSWin32') {
    my $flags = App::Martha::ClassicControls::theme_flags();
    ok($flags & App::Martha::ClassicControls::STAP_ALLOW_NONCLIENT(),
        'native Windows caption and non-client frame remain themed');
    ok(!($flags & App::Martha::ClassicControls::STAP_ALLOW_CONTROLS()),
        'native process has classic client controls enabled');
    my $style = $frame->GetWindowStyleFlag;
    for my $flag (Wx::wxCAPTION(), Wx::wxRESIZE_BORDER(), Wx::wxSYSTEM_MENU(),
                  Wx::wxMINIMIZE_BOX(), Wx::wxMAXIMIZE_BOX(), Wx::wxCLOSE_BOX()) {
        ok($style & $flag, "native frame retains window style $flag");
    }
    require Time::HiRes;
    my $await = sub {
        my ($predicate) = @_;
        my $deadline = Time::HiRes::time() + 3;
        until ($predicate->() || Time::HiRes::time() >= $deadline) {
            $app->Yield;
            Time::HiRes::sleep(0.05);
        }
        $app->Yield;
        return !!$predicate->();
    };
    $frame->Maximize(1);
    ok($await->(sub { $frame->IsMaximized }), 'native frame maximizes');
    $frame->Maximize(0);
    ok($await->(sub { !$frame->IsMaximized }), 'native frame restores from maximized');
    $frame->Iconize(1);
    ok($await->(sub { $frame->IsIconized }), 'native frame minimizes');
    $frame->Iconize(0);
    ok($await->(sub { !$frame->IsIconized }), 'native frame restores from minimized');
    $frame->Raise;
    $frame->Layout;
    $app->Yield;
}
ok($frame->{project_quick}->isa('Wx::Button'), 'Quick Package retains native button');
is($frame->{project_quick}->GetName, 'Quick Package', 'Quick Package retains accessible name');
ok($frame->{project_quick}->GetBitmap->IsOk, 'Quick Package has an icon');
my $lightning=$frame->{project_quick}->GetBitmap->ConvertToImage;
my $gold=0;
for my $x (0..$lightning->GetWidth-1) {
    for my $y (0..$lightning->GetHeight-1) {
        ++$gold if $lightning->GetRed($x,$y)==244 && $lightning->GetGreen($x,$y)==183
            && $lightning->GetBlue($x,$y)==43;
    }
}
ok($gold>0, 'Quick Package icon has original gold lightning fill');
ok($frame->{perl_script_path}->isa('Wx::TextCtrl'), 'source field retains native edit control');
ok($frame->{project_environment_choice}->isa('Wx::Choice'), 'environment retains native choice');
ok($frame->{iss_chk_desktop_icon}->isa('Wx::CheckBox'), 'installer retains native checkbox');
check_border($frame->{panel_1}, 'main notebook');
check_tabs($frame->{notebook_1}, 'project navigation',
    qr/^Package Application$/, qr/^Makefile(?: \(unavailable\))?$/, qr/^Inno Setup(?: \(unavailable\))?$/);
check_tabs($frame->{inno_pages}, 'installer navigation', qr/^Installer$/, qr/^Branding$/);
my $field_font = $frame->{perl_script_path}->GetFont;
is($field_font->GetPointSize, $frame->{general_config_tab}->GetFont->GetPointSize,
    'source input retains its native size');
is($field_font->GetWeight, $frame->{general_config_tab}->GetFont->GetWeight,
    'source input retains its native weight');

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
        if ($name eq 'Quick Package failed') {
            my @bitmaps=grep { $_->isa('Wx::StaticBitmap') } $dialog->GetChildren;
            ok(@bitmaps && $bitmaps[0]->GetBitmap->IsOk,'Quick Package failure has visible severity artwork');
            is($frame->_activity_led_mode,'failed','error dialog drives red LED');
        }
        if ($name eq 'Dependency Provenance') {
            my ($tabs) = grep { $_->isa('Wx::Notebook') } $dialog->GetChildren;
            ok($tabs, 'dependency provenance retains native notebook');
            check_tabs($tabs, 'provenance navigation', qr/^Perl dependencies$/, qr/^Shared libraries$/);
        }
        if (($name eq 'About Martha' && $ENV{MARTHA_ACCENT_DIALOG_SCREENSHOT})
            || ($name eq 'Preferences' && $ENV{MARTHA_CLASSIC_DIALOG_SCREENSHOT})) {
            my $timer = Wx::Timer->new($dialog);
            Wx::Event::EVT_TIMER($dialog, $timer, sub {
                capture($dialog, $name eq 'Preferences' ? $ENV{MARTHA_CLASSIC_DIALOG_SCREENSHOT}
                    : $ENV{MARTHA_ACCENT_DIALOG_SCREENSHOT});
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
    $frame->show_dependency_provenance;
    $frame->_quick_package_choice('Quick Package failed','Fixture failure',['Done'],undef,'error');
    MyFrame::_message_box('Keep native buttons and text.', 'Martha accent test', Wx::wxOK(), $frame);
}
$frame->Destroy;
done_testing;
