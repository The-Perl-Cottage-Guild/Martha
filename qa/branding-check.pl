use strict;
use warnings;
use Cwd qw(abs_path);
use File::Temp qw(tempdir);
use Test::More;
use Wx qw(:everything);
use App::Martha::Artifacts ();
use App::Martha::InputKeys ();
use App::Martha::IconAssets ();

my $script = abs_path(shift // 'bin/martha');
open my $fh, '<:raw', $script or die "$script: $!";
my $code = do { local $/; <$fh> };
close $fh;
$code =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/ or die 'Missing Martha entry point';
eval $code or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
$frame->{notebook_1}->SetSelection(MyFrame::TAB_BRANDING());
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
# Exercise the real converter, including live changes and cancel.
$frame->{_proj_root} = $root;
sub conversion_dialog {
    my ($choice, $answer) = @_;
    my $timer = Wx::Timer->new($frame);
    Wx::Event::EVT_TIMER($frame,$timer->GetId,sub {
        $timer->Stop;
        my ($dialog) = grep { $_->isa('Wx::Dialog') && $_->IsShown } $frame->GetChildren;
        ok($dialog,'conversion dialog opened');
        return unless $dialog;
        my ($fit) = grep { $_->GetName eq 'Image fit' } $dialog->GetChildren;
        is($fit->GetSelection,0,'first conversion defaults to fitting the whole image');
        $fit->SetSelection($choice);
        my $change = Wx::CommandEvent->new(wxEVT_COMMAND_CHOICE_SELECTED,$fit->GetId);
        $change->SetEventObject($fit);
        $fit->GetEventHandler->ProcessEvent($change);
        $dialog->EndModal($answer);
    });
    $timer->Start(20,1);
    return $frame->_convert_branding_icon($source,'app_icon');
}
my ($canceled) = conversion_dialog(1,wxID_CANCEL);
ok(!defined $canceled,'cancelling a crop leaves the selection untouched');
my ($converted,$mode) = conversion_dialog(1,wxID_OK);
ok($converted && -f $converted && $mode,'applying the crop writes an ICO');
my @frames = map { Wx::Image->new($converted,wxBITMAP_TYPE_ICO,$_) } 0..5;
is_deeply([map { $_->IsOk ? $_->GetWidth : 0 } @frames],[16,24,32,48,64,256],'true stored ICO frame sizes');

$frame->{perl_script_path}->ChangeValue($script);
$frame->{art_app_icon}->SetValue($ico);
$frame->{iss_appid}->ChangeValue('MarthaBrandingCheck');
$frame->{iss_chk_desktop_icon}->SetValue(0);
$frame->{art_desktop_icon}->SetValue('missing.ico');
my $art = $frame->_installer_artwork;
is_deeply($art,{setup_icon=>$ico},'build ignores disabled desktop and inherited shortcut artwork');
ok(eval { App::Martha::Artifacts::capture_inputs(values %$art); 1 },'installer staging needs no inactive artwork');
ok($frame->_render_iss_preview,'script renders with dormant missing Desktop icon');
my $iss = $frame->_iss_preview_text;
unlike($iss,qr/(?:missing[.]ico|IconFilename:)/,'shortcuts follow the application EXE');
like($iss,qr/^SetupIconFile=.+[.]ico/m,'Setup inherits from the application');
is_deeply($frame->_iss_artwork_import($iss,"$root/test.iss"),{},'reloading a managed script retains inheritance');
$frame->_load_iss_into_form($iss,"$root/test.iss",{});
is($frame->{art_setup_icon}->GetValue,'','reloaded Setup icon still inherits');
is($frame->{art_desktop_icon}->GetValue,'missing.ico','dormant custom icon survives managed reload');

{
    no warnings 'redefine';
    my @answers = (wxNO, wxYES, wxCANCEL);
    local *MyFrame::_message_box = sub { shift @answers };
    $iss =~ s/^SetupIconFile=.*$/SetupIconFile=other.ico/m;
    is_deeply($frame->_iss_artwork_import($iss,"$root/test.iss"),{},'edited script can keep project artwork choices');
    is_deeply($frame->_iss_artwork_import($iss,"$root/test.iss"),{setup_icon=>File::Spec->catfile($root,'other.ico')},
        'external explicit artwork requires an affirmative import choice');
    ok(!defined($frame->_iss_artwork_import($iss,"$root/test.iss")),'canceling an import leaves the project alone');
}
$frame->{_pending_makefile} = 'previous generated draft';
$frame->{_dll_report} = ['previous dependency report'];
$frame->{art_app_icon}->SetValue($converted);
is($frame->{_pending_makefile},'previous generated draft','editing artwork preserves draft Makefile');
is_deeply($frame->{_dll_report},['previous dependency report'],'editing artwork preserves DLL report');

if ($ENV{MARTHA_BRANDING_SCREENSHOT} && $^O ne 'MSWin32') {
    Wx::Yield();
    my $size = $frame->GetSize;
    system('import','-window','root','-crop',$size->GetWidth.'x'.$size->GetHeight.'+0+0',$ENV{MARTHA_BRANDING_SCREENSHOT});
}
$frame->Destroy;
done_testing;
