use strict;
use warnings;
use Test::More;
use Wx;
use File::Temp qw(tempdir);
use File::Spec;
use File::Path qw(make_path);
use JSON::PP;
my $installed=shift or die "Martha script required";
open my $fh,'<',$installed or die $!;
my $gui=do {local $/;<$fh>};
$gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/ or die "entry point";
eval $gui or die $@;
my $app=MyApp->new;
my $frame=$app->GetTopWindow;
my $base=tempdir(CLEANUP=>1);
$frame->Show(1);
$frame->SetSize(Wx::Size->new(1250,1000)) if $^O ne 'MSWin32';
$frame->Layout;
$app->Yield;
no warnings 'redefine';
my @warnings;
local *MyFrame::_message_box=sub { push @warnings,$_[0]; return Wx::wxOK() };
ok(!$frame->{button_browse_pl}->IsEnabled,'no orphan source Browse');
ok(!$frame->{perl_script_path}->IsEnabled,'no orphan source field');
ok(!$frame->{notebook_1}->_page_allowed(1),'Makefile unavailable initially');
ok(!$frame->{notebook_1}->_page_allowed(2),'Inno unavailable initially');
$frame->{notebook_1}->SetSelection(1);
is($frame->{notebook_1}->GetSelection,0,'programmatic rejected navigation stays put');
is(scalar @warnings,0,'programmatic rejected navigation is silent');
SKIP: {
    skip 'native mouse injection requires xdotool on GTK', 3 unless $^O ne 'MSWin32' && -x '/usr/bin/xdotool';
    my $book=$frame->{notebook_1};
    my ($bx,$by)=$book->GetScreenPositionXY;
    my ($w,$h)=$book->GetSizeWH;
    my ($x,$y);
    $frame->Raise; $frame->Update; $app->Yield; select undef,undef,undef,0.3; $app->Yield;
    FIND: for my $yy (20..40) {
        for (my $xx=5;$xx<$w;$xx+=5) {
            my ($idx)=$book->HitTest(Wx::Point->new($xx,$yy));
            if (defined($idx) && $idx==1) { ($x,$y)=($bx+$xx+35,$by+$yy+26); last FIND; }
        }
    }
    skip 'unavailable tab has no detected hit location', 3 unless defined $x;
    system('/usr/bin/xdotool','mousemove',$x,$y,'click',1);
    my $deadline=time+3;
    while (!@warnings && time<$deadline) { $app->Yield; select undef,undef,undef,0.05; }
    is($book->GetSelection,0,'native mouse attempt cannot change page');
    is(scalar @warnings,1,'one warning for a rejected mouse click');
    like($warnings[0]//' ',qr/Makefile.*unavailable/s,'warning identifies requested page');
    @warnings=();
}

my $root=File::Spec->catdir($base,'Empty Project');
make_path($root);
my $project=File::Spec->catfile($root,'Empty Project.wxp');
ok($frame->_persist_initial_project($project,$root,'','Empty Project',undef),'save and activate empty project');
ok(-f $project,'project file exists');
is($frame->{perl_script_path}->GetValue,'','new project has no entry');
ok($frame->{button_browse_pl}->IsEnabled,'empty project permits source selection');
ok($frame->{notebook_1}->_page_allowed(2),'empty project permits branding');
ok(!$frame->{notebook_1}->_page_allowed(1),'empty project cannot build Makefile');
like($frame->GetTitle,qr/Empty Project/,'active title');
$frame->{iss_app_version}->SetValue('2.3.4');
$frame->_refresh_packaging_dashboard;
like($frame->GetTitle,qr/\*/,'dirty title');
ok($frame->_save_project_to_path($project),'save empty project with settings');
$frame->_reset_project;
ok($frame->_open_project_from_path($project,1),'reopen empty project');
is($frame->{iss_app_version}->GetValue,'2.3.4','settings retained');
my $script=File::Spec->catfile($root,'app.pl');
ok($frame->_write_text_file($script,'print 1;'),'create source');
$frame->_use_perl_script($script);
is($frame->{perl_script_path}->GetValue,$script,'internal source attached');
is($frame->{iss_app_version}->GetValue,'2.3.4','entry selection preserves version');
my $outside=File::Spec->catfile($base,'outside.pl');
ok($frame->_write_text_file($outside,'print 2;'),'external fixture');
$frame->_use_perl_script($outside);
is($frame->{perl_script_path}->GetValue,$script,'external entry cannot change active source');
my $original=$frame->_project_settings_signature;
ok(!$frame->_persist_initial_project($project,$root,'','Collision',undef),'collision rejected');
is($frame->_project_settings_signature,$original,'failed initial save preserves current settings');
ok($frame->_save_project_to_path($project),'save with source');
unlink $script or die $!;
$frame->_reset_project;
ok($frame->_open_project_from_path($project,1),'reopen project with missing source');
is(File::Spec->canonpath($frame->{perl_script_path}->GetValue),File::Spec->canonpath($script),'recorded missing path retained');
ok($frame->{button_browse_pl}->IsEnabled,'missing entry is recoverable');
ok(!$frame->{package_build_through}->IsEnabled,'missing entry blocks build');
$frame->_reset_project;
{
    local *Wx::Dialog::ShowModal=sub {
        my ($dlg)=@_;
        return Wx::wxID_CANCEL() unless $dlg->GetTitle eq 'New Project';
        my @fields=grep { $_->isa('Wx::TextCtrl') } $dlg->GetChildren;
        $fields[0]->SetValue('Created Through Dialog');
        $fields[1]->SetValue($base);
        return Wx::wxID_OK();
    };
    $frame->start_new_project;
    ok(-f File::Spec->catfile($base,'Created Through Dialog','Created Through Dialog.wxp'),'New Project dialog creates project file');
    is($frame->{perl_script_path}->GetValue,'','New Project dialog needs no source');
}
done_testing;

