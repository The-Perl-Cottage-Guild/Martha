use strict;
use warnings;
use Cwd qw(abs_path);
use File::Temp qw(tempdir);
use Test::More;
use Wx qw(wxEVT_COMMAND_BUTTON_CLICKED wxEVT_COMMAND_CHECKBOX_CLICKED wxBITMAP_TYPE_PNG wxBITMAP_TYPE_ICO);
use App::Martha::IconAssets ();

my $script = abs_path(shift // 'bin/martha');
open my $fh, '<:raw', $script or die "$script: $!";
my $code = do { local $/; <$fh> };
close $fh;
$code =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/ or die 'Missing Martha entry point';
eval $code or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
$app->Yield;
ok(!$frame->{makefile_tab}->IsEnabled && !$frame->{inno_container}->IsEnabled,'empty startup disables project tabs');
ok(!$frame->{project_save}->IsEnabled && !$frame->{menu_save_project}->IsEnabled && !$frame->{menu_save_project_as}->IsEnabled,'empty startup disables all save actions');
ok($frame->{project_new}->IsEnabled && $frame->{project_open}->IsEnabled && $frame->{project_import}->IsEnabled,'empty startup supports starting a project');
$frame->{notebook_1}->SetSelection(2);
$app->Yield;
is($frame->{notebook_1}->GetSelection,0,'empty startup vetoes installer page navigation');
ok(!$frame->{convert_app_icon}->IsEnabled,'empty startup cannot convert icons');
my $blocked=0;
{
    no warnings 'redefine';
    local *MyFrame::_choose_branding_asset=sub { $blocked++ };
    my $button=$frame->{convert_app_icon};
    my $click=Wx::CommandEvent->new(wxEVT_COMMAND_BUTTON_CLICKED,$button->GetId);
    $click->SetEventObject($button);
    $button->GetEventHandler->ProcessEvent($click);
}
is($blocked,0,'synthetic click cannot bypass disabled conversion');
my $root = tempdir(CLEANUP => 1);
$frame->{_source_root}=$root;
$frame->_sync_derived_fields;
ok($frame->{inno_container}->IsEnabled && !$frame->{makefile_tab}->IsEnabled,'imported folder can prepare branding before source selection');
$frame->{notebook_1}->SetSelection(2);
is($frame->{notebook_1}->GetSelection,2,'working directory enables Inno Setup');
$frame->{inno_pages}->SetSelection(1);
$app->Yield;
my $entry="$root/main.pl";
open my $pl,'>',$entry or die $!; print {$pl} "print 1;\n"; close $pl;
$frame->_use_perl_script($entry);
$frame->_refresh_packaging_dashboard;
ok($frame->{makefile_tab}->IsEnabled && $frame->{iss_btn_generate}->IsEnabled,'valid source enables Makefile and preview before build');
ok(!$frame->{iss_btn_compile}->IsEnabled && !$frame->{button_7}->IsEnabled,'missing current build disables compile and run');
$app->Yield;
my @widths=map {$_->GetMinSize->GetWidth} @{$frame}{qw(iss_btn_generate iss_btn_save button_6 iss_btn_compile button_7 edit_iss)};
ok(!grep({$_ != $widths[0]} @widths),'installer action widths normalized');
my @rendered=map {$_->GetSize->GetWidth} @{$frame}{qw(iss_btn_generate iss_btn_save button_6 iss_btn_compile button_7 edit_iss)};
ok(!grep({$_ != $rendered[0]} @rendered),'installer action rendered widths normalized');
ok($frame->{iss_chk_launch}->GetValue && $frame->{iss_chk_launch_checked}->GetValue,'both launch defaults are checked');
my $set_check=sub {
    my ($key,$value)=@_;
    my $button=$frame->{$key};
    $button->SetValue($value);
    my $event=Wx::CommandEvent->new(wxEVT_COMMAND_CHECKBOX_CLICKED,$button->GetId);
    $event->SetEventObject($button);
    $button->GetEventHandler->ProcessEvent($event);
};
$set_check->('iss_chk_launch',0);
ok(!$frame->{iss_chk_launch_checked}->IsEnabled && $frame->{iss_chk_launch_checked}->GetValue,'launch choice preserved while parent is off');
$set_check->('iss_chk_launch',1);
ok($frame->{iss_chk_launch_checked}->IsEnabled && $frame->{iss_chk_launch_checked}->GetValue,'launch default restored when enabled');
$set_check->('iss_chk_desktop_icon',0);
ok(!$frame->{convert_desktop_icon}->IsEnabled && !$frame->{art_desktop_icon}->IsEnabled,'desktop artwork disabled with task off');
$set_check->('iss_chk_desktop_icon',1);
ok($frame->{convert_desktop_icon}->IsEnabled,'desktop artwork enabled with task on');

for my $key (qw(app_icon setup_icon start_icon desktop_icon welcome header)) {
    my $asset=$frame->_branding_effective_asset($key);
    ok(-f $asset,"default $key exists");
    ok(Wx::Image->new($asset,Wx::wxBITMAP_TYPE_ANY())->IsOk,"default $key decodes");
}
is($frame->_branding_effective_asset('setup_icon'),$frame->_branding_effective_asset('app_icon'),'default setup inherits default application');
my $default_iss=$frame->_generated_iss_text;
like($default_iss,qr/^SetupIconFile=.*application[.]ico$/m,'default setup icon in generated script');
like($default_iss,qr/^WizardImageFile=.*welcome[.]bmp$/m,'default welcome in script');
like($default_iss,qr/^WizardSmallImageFile=.*header[.]bmp$/m,'default header in script');
unlike($default_iss,qr/IconFilename:/,'inherited shortcuts use executable icon');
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
{
    require App::Martha::BatchBuild;
    require App::Martha::FileOps;
    local $frame->{_batch_build}=1;
    my $hash=App::Martha::FileOps::fingerprint($source);
    my $batch_icon=App::Martha::BatchBuild::artwork($frame,'icon',$source);
    is(App::Martha::FileOps::fingerprint($batch_icon),App::Martha::FileOps::fingerprint($ico),'batch conversion uses the same multi-size fit');
    my $jpeg="$root/input.jpg";
    ok($loaded->SaveFile($jpeg,Wx::wxBITMAP_TYPE_JPEG()),'create a JPEG fixture');
    my $jhash=App::Martha::FileOps::fingerprint($jpeg);
    my $wizard=App::Martha::BatchBuild::artwork($frame,'welcome',$jpeg);
    ok($wizard =~ /[.]png$/ && Wx::Image->new($wizard,wxBITMAP_TYPE_PNG)->IsOk,'batch JPEG wizard image converts to PNG');
    is(App::Martha::BatchBuild::artwork($frame,'welcome',$jpeg),$wizard,'same conversion reuses content-addressed asset');
    is(App::Martha::FileOps::fingerprint($source),$hash,'batch conversion leaves PNG unchanged');
    is(App::Martha::FileOps::fingerprint($jpeg),$jhash,'batch conversion leaves JPEG unchanged');
}
$frame->{art_app_icon}->SetValue($ico);
$frame->_refresh_packaging_dashboard;
ok($frame->{preview_app_icon}->IsEnabled && $frame->{preview_desktop_icon}->IsEnabled,'blank desktop override previews inherited icon');
$frame->{art_welcome}->SetValue($source);
$frame->{art_header}->SetValue($source);
$frame->generate_iss_preview;
my $iss=$frame->_iss_preview_text;
like($iss,qr/^WizardImageFile=.*input[.]png$/m,'welcome artwork is in the generated script');
like($iss,qr/^WizardSmallImageFile=.*input[.]png$/m,'header artwork is in the generated script');
like($iss,qr/^DisableWelcomePage=no$/m,'welcome page enabled with selected artwork');
like($iss,qr/^Filename: .*Flags: nowait postinstall skipifsilent$/m,'Finish launch is checked in generated script');
$frame->{iss_chk_desktop_icon}->SetValue(0);
my $inactive_key=$frame->_packaging_stage_keys->{installer};
$frame->{art_desktop_icon}->SetValue("$root/missing.ico");
is($frame->_packaging_stage_keys->{installer},$inactive_key,'inactive desktop artwork does not invalidate installer');
$frame->{art_desktop_icon}->SetValue('');
$frame->{iss_chk_desktop_icon}->SetValue(1);
my $prior_key=$frame->_packaging_stage_keys->{installer};
$frame->{art_header}->SetValue('');
isnt($frame->_packaging_stage_keys->{installer},$prior_key,'branding change invalidates installer fingerprint');
$frame->{iss_chk_launch_checked}->SetValue(0);
$frame->generate_iss_preview;
like($frame->_iss_preview_text,qr/^Filename: .*Flags: nowait postinstall skipifsilent unchecked$/m,'explicit unchecked option appears in generated script');
$frame->{iss_chk_launch_checked}->SetValue(1);
$frame->generate_iss_preview;
my $project = "$root/test.wxp";
$frame->{art_desktop_icon}->ChangeValue('0');
ok($frame->_save_project_to_path($project),'project saves legacy zero without propagating it');
my $saved=App::Martha::ProjectFormat::parse($frame->_read_text_file($project));
is($saved->{branding}{desktop_icon},'','legacy zero saved as empty path');
$frame->_apply_project_state($saved,$project);
is($frame->{art_desktop_icon}->GetValue,'','reopened desktop override is blank');
$frame->_refresh_packaging_dashboard;
{
    local $frame->{_build_in_progress}=1;
    $frame->_refresh_packaging_dashboard;
    ok(!$frame->{convert_app_icon}->IsEnabled && !$frame->{project_environment_choice}->IsEnabled && !$frame->{project_new}->IsEnabled,'busy inhibits conflicting actions');
    ok($frame->{package_copy_output}->IsEnabled && $frame->{makefile_tab}->IsEnabled,'busy retains access to output');
}
$frame->_refresh_packaging_dashboard;
ok($frame->{convert_app_icon}->IsEnabled,'after busy finishes actions return');
$frame->_reset_project;
is($frame->{notebook_1}->GetSelection,0,'reset returns to Package Application');
ok(!$frame->{makefile_tab}->IsEnabled && !$frame->{inno_container}->IsEnabled,'reset disables tabs again');
$frame->Destroy;
done_testing;
