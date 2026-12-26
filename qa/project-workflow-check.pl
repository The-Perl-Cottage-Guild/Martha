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
# The LED cluster is shared by all pages; state derives from actual work,
# not a perpetual animation.
$frame->_update_activity_leds;
is($frame->_activity_led_mode,'waiting','empty project is amber');
ok($frame->{activity_leds}->IsShown,'shared indicators visible');
{
    local $frame->{_activity_import}=1;
    is($frame->_activity_led_mode,'working','active import blinks green');
    local $frame->{_stop_after_step}=1;
    is($frame->_activity_led_mode,'waiting','stop requested is amber');
}
{
    local $frame->{_activity_result}='failed';
    is($frame->_activity_led_mode,'failed','failed operation is red');
}
{
    local $frame->{_activity_thinking}=1;
    is($frame->_activity_led_mode,'waiting','indeterminate preflight is amber');
    local $frame->{_activity_installing}=1;
    is($frame->_activity_led_mode,'working','active dependency installation signals work');
    local $frame->{_activity_waiting}=1;
    is($frame->_activity_led_mode,'waiting','user decision takes priority over work');
    local $frame->{_activity_dialog_error}=1;
    is($frame->_activity_led_mode,'failed','error takes priority over waiting');
}
{
    my $dialog=Wx::Dialog->new($frame,Wx::wxID_ANY(),'Waiting fixture');
    local *Wx::Dialog::ShowModal=sub {
        is($frame->_activity_led_mode,'waiting','decision modal is steady amber');
        return Wx::wxID_CANCEL();
    };
    is($frame->_activity_waiting_modal($dialog),Wx::wxID_CANCEL(),'modal return code preserved');
    $dialog->Destroy;
}
my $active_root=$frame->{_source_root};
my $active_wxp=$frame->{_project_saved_path};
my $external_dir=File::Spec->catdir($base,'External source');
make_path($external_dir);
my $external=File::Spec->catfile($external_dir,'demo.pl');
$frame->_write_text_file($external,'print 42;');
my $resource=File::Spec->catfile($external_dir,'resource.txt');
$frame->_write_text_file($resource,'resource');
my $decision=Wx::wxCANCEL();
my @dialogs;
{
    local *MyFrame::_message_box=sub { push @dialogs,$_[1]; return $decision };
    local *MyFrame::_choose_perl_script=sub { $external };
    $frame->select_perl_script;
    is($frame->{perl_script_path}->GetValue,'','cancel external import keeps empty entry');
    ok(!-e File::Spec->catfile($active_root,'demo.pl'),'cancel creates no copy');
    $decision=Wx::wxYES();
    $frame->{iss_app_version}->SetValue('4.5.6');
    $frame->select_perl_script;
    my $copy=File::Spec->catfile($active_root,'demo.pl');
    is(File::Spec->canonpath($frame->{perl_script_path}->GetValue),File::Spec->canonpath($copy),'Browse imports external script into active project');
    ok(-f $external && -f $copy,'source and imported copy both exist');
    ok(!-e File::Spec->catfile($active_root,'resource.txt'),'single-script choice copies no adjacent data');
    is($frame->{iss_app_version}->GetValue,'4.5.6','import preserves settings');
    is($frame->{_project_saved_path},$active_wxp,'import preserves project identity');
    ok($frame->_open_project_from_path($active_wxp,1),'import persisted automatically');
    is(File::Spec->canonpath($frame->{perl_script_path}->GetValue),File::Spec->canonpath($copy),'reopened project uses copied entry');
    $decision=Wx::wxNO();
    $frame->select_perl_script;
    ok(!-e File::Spec->catfile($active_root,'resource.txt'),'folder collision cannot partially copy resources');
    is(File::Spec->canonpath($frame->{perl_script_path}->GetValue),File::Spec->canonpath($copy),'collision keeps entry');
    my $other=File::Spec->catfile($external_dir,'other.pl');
    $frame->_write_text_file($other,'print 99;');
    {
        local *MyFrame::_choose_perl_script=sub { $other };
        local *MyFrame::_save_project_to_path=sub {0};
        $decision=Wx::wxYES();
        $frame->select_perl_script;
        ok(!-e File::Spec->catfile($active_root,'other.pl'),'failed project save rolls back copy');
        is(File::Spec->canonpath($frame->{perl_script_path}->GetValue),File::Spec->canonpath($copy),'failed save restores previous entry');
    }
}
delete $frame->{_activity_result};
is($frame->_activity_led_mode,'ready','valid idle project steady green');
{
    local $frame->{_build_in_progress}=1;
    is($frame->_activity_led_mode,'working','build activity drives green blinking');
}
$frame->{notebook_1}->SetSelection(2);
$app->Yield;
ok($frame->{activity_leds}->IsShown,'LEDs visible on Inno Setup');
$frame->{notebook_1}->SetSelection(0);
# Missing project and first generated files are created with no prompts.
{
    local *MyFrame::_message_box=sub { die "Unexpected dialog: $_[1]: $_[0]" };
    local *Wx::FileDialog::ShowModal=sub { die "Unexpected file picker: ".$_[0]->GetTitle };
    unlink $active_wxp or die $!;
    ok($frame->_ensure_project_file,'deleted WXP recreated automatically');
    ok(-f $active_wxp,'WXP exists after recovery');
    local *MyFrame::_makefile_inputs=sub {'fixture-key'};
    $frame->{_pending_makefile}="all:\n\tperl -e 1\n";
    $frame->{_pending_recipe_key}='fixture-key';
    ok($frame->_save_generated_makefile,'first generated Makefile saved without dialog');
    ok(-f $frame->{_makefile_saved_path},'default Makefile exists');
    my $iss=$frame->_save_reviewed_iss("[Setup]\nAppName=Test\n",1,0);
    ok($iss && -f $iss,'first generated installer script saved without dialog');
    unlink $frame->{_makefile_saved_path} or die $!;
    $frame->{_pending_makefile}="all:\n\tperl -e 1\n";
    $frame->{_pending_recipe_key}='fixture-key';
    ok($frame->_save_generated_makefile,'deleted Makefile recreated without dialog');
    unlink $iss or die $!;
    ok($frame->_save_reviewed_iss("[Setup]\nAppName=Test\n",1,0),'deleted installer script recreated without dialog');
}
# The first action can be Import with one explicit file (no prior project).
$frame->_reset_project;
{
    my $dest=File::Spec->catdir($base,'First import projects');
    local *MyFrame::_default_projects_folder=sub { $dest };
    local *MyFrame::_check_project_dependencies=sub {1};
    local *MyFrame::_message_box=sub { die "Unexpected first import dialog: $_[1]: $_[0]" };
    local *Wx::Dialog::ShowModal=sub {
        my ($dlg)=@_;
        die "Unexpected dialog: ".$dlg->GetTitle unless $dlg->GetTitle eq 'Import Project Source';
        my @fields=grep { $_->isa('Wx::TextCtrl') } $dlg->GetChildren;
        $fields[0]->SetValue($external);
        return Wx::wxID_OK();
    };
    $frame->import_project_source;
    my $new_root=File::Spec->catdir($dest,'demo');
    ok(-f File::Spec->catfile($new_root,'demo.wxp'),'first-action script import immediately creates WXP');
    ok(-f File::Spec->catfile($new_root,'demo.pl'),'first-action import copies selected source');
    ok(!-e File::Spec->catfile($new_root,'resource.txt'),'first-action script import copies only selected file');
    is(File::Spec->canonpath($frame->{perl_script_path}->GetValue),File::Spec->canonpath(File::Spec->catfile($new_root,'demo.pl')),'first-action imported entry active');
}
my $bundle=File::Spec->catdir($base,'External bundle');
make_path($bundle,File::Spec->catdir($bundle,'share'));
my $bundle_entry=File::Spec->catfile($bundle,'bundle.pl');
$frame->_write_text_file($bundle_entry,'print 123;');
$frame->_write_text_file(File::Spec->catfile($bundle,'share','data.txt'),'data');
{
    local *MyFrame::_message_box=sub { return Wx::wxNO() if $_[1] eq 'Import Perl Source'; die "Unexpected dialog: $_[1]: $_[0]" };
    local *MyFrame::_choose_perl_script=sub { $bundle_entry };
    $frame->select_perl_script;
    my $dest=$frame->{_source_root};
    ok(-f File::Spec->catfile($dest,'bundle.pl'),'confirmed folder import adds selected script');
    ok(-f File::Spec->catfile($dest,'share','data.txt'),'confirmed folder import preserves adjacent resource layout');
    ok(-f $bundle_entry,'folder import leaves original source');
}

# Quick Package: shared import dialog, explicit entry, safe cancellation
# and controller transitions using simulated native worker outcomes.
$frame->_reset_project;
{
    my $dest=File::Spec->catdir($base,'Quick projects');
    my @choices;
    local *MyFrame::_default_projects_folder=sub { $dest };
    local *MyFrame::_check_project_dependencies=sub { is($_[1],0,'quick checks dependencies without redundant review'); 1 };
    local *MyFrame::_message_box=sub { die "Unexpected quick dialog: $_[1]: $_[0]" };
    local *MyFrame::_quick_package_choice=sub { push @choices,$_[2]; return (2,1) };
    local *Wx::Dialog::ShowModal=sub {
        my ($dlg)=@_;
        die "Unexpected quick dialog: ".$dlg->GetTitle unless $dlg->GetTitle eq 'Quick Package';
        my @fields=grep { $_->isa('Wx::TextCtrl') } $dlg->GetChildren;
        $fields[0]->SetValue($external);
        return Wx::wxID_OK();
    };
    ok($frame->{project_quick}->IsEnabled,'Quick Package available before project creation');
    $frame->_quick_package_start;
    my $new_root=File::Spec->catdir($dest,'demo');
    ok(-f File::Spec->catfile($new_root,'demo.wxp'),'quick saves new project before offering packaging');
    ok(-f File::Spec->catfile($new_root,'demo.pl'),'quick copies identified script');
    ok(-f $external,'quick retains original source');
    ok(-f File::Spec->catfile($new_root,'resource.txt'),'quick defaults to copying containing directory resources');
    is($frame->{makefile_exe}->GetValue,'demo.exe','new quick project already has executable filename');
    is($frame->{iss_output_base}->GetValue,'demo-1.0.0-setup','new quick project already has installer filename');
    like($choices[0],qr/Dependencies are ready/,'ready choice after dependency check');
    ok(!$frame->{_quick_package},'cancel leaves saved project and ends quick workflow');
}
{
    my $state = {phase=>'ready',project=>$frame->{_project_saved_path},zip=>1};
    $frame->{_quick_package}=$state;
    my @ready;
    local *MyFrame::_quick_package_choice=sub { push @ready,$_[3]; return (0,1) };
    local *MyFrame::_run_dashboard_action=sub { $_[2]->() };
    local *MyFrame::_test_project_source=sub { 1 };
    $frame->_quick_package_tick;
    is($state->{phase},'source_launched','source choice launches independently');
    ok(!$frame->{_packaging_active},'source launch does not occupy packaging worker');
    is(scalar @ready,1,'one initial ready dialog');
    ok(!exists $state->{dependency_key},'dependencies rechecked after optional source run');
    {
        local *MyFrame::_quick_package_choice=sub { return (1,1) };
        local *MyFrame::_start_package_operation=sub {
            my ($self,$endpoint,$force)=@_;
            is($endpoint,'installer','Quick Package uses the installer endpoint');
            is($force,1,'Quick Package uses forced Rebuild All');
            $self->{_package_operation}={id=>'test',endpoint=>$endpoint,force=>$force,built_this_operation=>1};
        };
        $frame->_quick_package_tick;
    }
    is($state->{phase},'packaging','package awaits verified operation');
    $frame->_stop_package_operation('Requested installer built.',1);
    is($state->{phase},'package_done','actual operation result advances quick controller');
    {
        local *MyFrame::_packaging_snapshot=sub {{build=>[1],compiled=>1,zipped=>0}};
        local *MyFrame::_export_portable_zip=sub { is_deeply([@_[1,2]],[1,1],'portable ZIP uses automatic background export'); $_[0]->{_packaging_active}='zip' };
        $frame->_quick_package_tick;
    }
    is($state->{phase},'zip','ZIP runs as a separate worker stage');
    delete $frame->{_packaging_active};
    $state->{phase}='complete';
    $state->{zip_ok}=0;
    {
        local *MyFrame::_packaging_snapshot=sub {{build=>[1],compiled=>1,zipped=>0}};
        local *MyFrame::_built_exe_path=sub {'fixture.exe'};
        local *MyFrame::_record_first_generated_file=sub {1};
        local *MyFrame::_quick_package_choice=sub {
            like($_[2],qr/Packaging incomplete/,'failed ZIP cannot report complete');
            return (-1,0);
        };
        $frame->_quick_package_tick;
    }
    ok(!$frame->{_quick_package},'completion dismisses workflow state');
    {
        local *MyFrame::_packaging_snapshot=sub {{build=>[1],compiled=>1,zipped=>1}};
        local *MyFrame::_built_exe_path=sub {'fixture.exe'};
        local *MyFrame::_record_first_generated_file=sub {1};
        local *MyFrame::_refresh_packaging_dashboard=sub {};
        local *MyFrame::_quick_package_choice=sub { die 'Unexpected success modal' };
        local $frame->{_iss_last_installer_path}='fixture-setup.exe';
        local $frame->{_zip_path}='fixture.zip';
        $frame->{_quick_package}={phase=>'complete',project=>$frame->{_project_saved_path},
            result=>{completed=>1,endpoint=>'installer'},exe_ok=>1,installer_ok=>1,zip=>1,zip_ok=>1};
        $frame->_quick_package_tick;
        ok(!$frame->{_quick_package},'verified success returns without success modal');
        like($frame->{package_output}->GetValue,qr/\[quick\] Packaging complete/,'success reported in Output');
        $frame->{_quick_package}={phase=>'complete',project=>$frame->{_project_saved_path},
            result=>{completed=>1,endpoint=>'exe'},exe_ok=>1,installer_ok=>0,zip=>1,zip_ok=>1};
        $frame->_quick_package_tick;
        ok(!$frame->{_quick_package},'agreed EXE-only fallback finishes without modal');
        like($frame->{package_output}->GetValue,qr/Skipped \(EXE only selected\)/,'skipped installer is explicit');
    }

}

# Reproduce _49 with a persisted project that lacks both names. The actual
require App::Martha::WorkerQueue;
# operation snapshot and queue completion must agree after scan preparation.
{
    my $root=File::Spec->catdir($base,'Fresh legacy Quick'); make_path($root);
    my $entry=File::Spec->catfile($root,'field-notes.pl');
    my $project=File::Spec->catfile($root,'field-notes.wxp');
    $frame->_write_text_file($entry,'print 1;');
    ok($frame->_persist_initial_project($project,$root,$entry,'Field Notes',undef),'persist fresh project');
    $frame->{makefile_exe}->ChangeValue('');
    $frame->{iss_output_base}->ChangeValue('');
    $frame->{_iss_pending_seed}=0;
    $frame->{_iss_seeded_from_script}=1;
    local *MyFrame::_dependency_environment=sub {{perl=>$^X}};
    local *MyFrame::_pcdem_build_environment=sub {{perl=>$^X}};
    local *MyFrame::_selected_inno_compiler=sub {'fixture-ISCC.exe'};
    local *MyFrame::_message_box=sub { die "Unexpected packaging dialog: $_[1] $_[0]" };
    local *MyFrame::_build_project_exe=sub {
        my $self=shift;
        $self->_compute_project_layout_from_script($entry);
        $self->_ensure_default_exe_name_from_script($entry);
        $self->_normalize_exe_configuration;
        $self->_sync_derived_fields;
        my $state=$self->_operation_state;
        is(App::Martha::PackagePlan::next_step($self->{_package_operation},$state),'build',
            'actual operation key stable after scan default preparation');
        $self->{_scan_operation}='build';
        $self->{_scan_inputs}=$self->_makefile_inputs;
        $self->{_worker_active_attempt}='mock-native-scan';
        $self->{_build_in_progress}=1;
        return 1;
    };
    ok($frame->_start_package_operation('installer',1),'actual forced packaging controller starts');
    is($frame->{makefile_exe}->GetValue,'field-notes.exe','preflight repaired missing EXE name');
    is($frame->{iss_output_base}->GetValue,'field-notes-1.0.0-setup','preflight repaired missing installer name');
    my $began=0;
    local *MyFrame::run_makefile_file=sub { $_[0]->{_build_in_progress}=1; ++$began; };
    $frame->{_q}->enqueue({attempt=>'mock-native-scan',payload=>{type=>'DONE',exit_code=>0,dlls=>[],makefile=>"all:\n\tperl -e 1\n"}});
    $frame->_drain_worker_queue;
    is($began,1,'scan completion advances through real automatic makefile save');
    ok(-f $frame->{_makefile_saved_path},'automatic Makefile physically saved');
    $frame->{_build_in_progress}=0;
    $frame->_stop_package_operation('Canceled by user.');
    # A real mutation still prevents continuation.
    ok($frame->_start_package_operation('installer',1),'second rebuild starts');
    $frame->{makefile_exe}->ChangeValue('different.exe');
    $frame->{_q}->enqueue({attempt=>'mock-native-scan',payload=>{type=>'DONE',exit_code=>0,dlls=>[],makefile=>"all:\n\tperl -e 1\n"}});
    $frame->_drain_worker_queue;
    is($began,1,'genuine setting change prevented build');
    like($frame->{_last_package_operation_reason},qr/Build inputs changed/,'exact reason retained');
    is($frame->_activity_led_mode,'failed','unexpected stop shows red');
}
done_testing;

