use strict;
use warnings;
use Wx;
use Test::More;
use File::Spec;
use File::Temp qw(tempdir);
use App::Martha::InputKeys;
use App::Martha::FileOps;
my ($script) = @ARGV;
open my $fh, '<', $script or die $!;
my $gui = do { local $/; <$fh> };
die "Missing app entry point" unless $gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/;
eval $gui or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
my $dir = tempdir('Martha ISS overwrite XXXXX', TMPDIR=>1, CLEANUP=>1);
my $source = File::Spec->catfile($dir, 'app.pl');
App::Martha::FileOps::write_bytes($source, "print qq(example\\n);\n", '');
$frame->_use_perl_script($source);
$frame->{_overwrite_makefile} = 1; # independent
$frame->{_overwrite_installer} = 0;
$frame->{notebook_1}->SetSelection(2);
my $path = $frame->_default_iss_path;
my $read = sub { App::Martha::FileOps::read_bytes($_[0] // $path) };
my ($response, $remember, @dialogs);
my $perform = sub {
    my ($dashboard) = @_;
    no warnings 'redefine';
    local *MyFrame::_message_box = sub {
        push @dialogs, [@_[0,1,4,5], $_[6] ? $_[7] : ''];
        die "Unexpected dialog: $_[1] / $_[0]" unless defined $response;
        ${$_[6]} = 1 if $remember && ref($_[6]) eq 'SCALAR';
        return $response;
    };
    return $frame->save_iss_file unless $dashboard;
    my ($text,$managed,$consent) = $frame->_installer_candidate_text(1);
    return $frame->_save_reviewed_iss($text,$managed,$consent);
};
ok($perform->(), 'initial GUI save uses default path without prompting');
ok(-f $path, 'generated installer.iss exists');
my $before = $read->();
ok($perform->(1),'identical dashboard script is reused without prompt');
is($read->(),$before,'identical script bytes preserved');
$frame->{iss_chk_launch_checked}->SetValue(0);
$response = Wx::wxCANCEL();
ok(!$perform->(1),'cancelled overwrite stops the operation');
is(scalar @dialogs,1,'one overwrite prompt for changed project settings');
is($dialogs[-1][4],'Always overwrite generated installer scripts for this project','independent preference offered');
is($read->(),$before,'cancellation preserves previous bytes');
is($frame->_iss_preview_text,$before,'cancellation preserves previous preview');
is($frame->{_overwrite_installer},'0','cancel does not enable preference');
$response = Wx::wxYES(); $remember = 1;
ok($perform->(1),'approved overwrite saves current project settings');
like($read->(),qr/Flags: nowait postinstall skipifsilent unchecked/,'unchecked option actually saved');

is($frame->{_overwrite_installer},'1','successful overwrite remembers preference');
is($frame->{_overwrite_makefile},'1','Makefile preference untouched');
my $state = $frame->_project_state_hash;
is($state->{overwrite_makefile},1,'Makefile preference serialized');
is($state->{overwrite_installer},1,'installer preference serialized');

undef $response; $remember = 0;
$frame->{iss_chk_launch_checked}->SetValue(1);
ok($perform->(1),'managed script auto-overwrites with preference enabled');
unlike($read->(),qr/Flags: nowait postinstall skipifsilent unchecked/,'checked launch actually saved');
my $edited = $read->() . "; external custom edit\n";
App::Martha::FileOps::write_bytes($path,$edited,App::Martha::FileOps::fingerprint($path));
$frame->{iss_chk_launch_checked}->SetValue(0);
$response = Wx::wxCANCEL(); @dialogs=();
ok(!$perform->(1),'external edit still needs consent despite always-overwrite preference');
is(scalar @dialogs,1,'one review instead of competing-preview blocker');
like($dialogs[0][0],qr/manual edits/,'warns about manual edits');
is($read->(),$edited,'external manual edit preserved');
my $old_preview = $frame->_iss_preview_text . "; unsaved custom preview\n";
$frame->_set_preview_text($old_preview);
@dialogs=();
ok(!$perform->(1),'both edited states are cancellable with one decision');
is(scalar @dialogs,1,'single conflict decision');
like($dialogs[0][0],qr/edited preview will also be replaced/,'explicit unsaved-preview warning');
is($read->(),$edited,'cancel preserves edited disk file');
is($frame->_iss_preview_text,$old_preview,'cancel preserves custom preview');
$response = Wx::wxYES();
ok($perform->(1),'explicit overwrite resolves both edited representations');
like($read->(),qr/skipifsilent unchecked/,'regenerated project settings are authoritative');
unlike($read->(),qr/custom edit|custom preview/,'both obsolete edits replaced only after consent');
$frame->{_overwrite_installer} = 0;
$frame->{iss_chk_launch_checked}->SetValue(1);
my $alternate = File::Spec->catfile($dir,'alternate.iss');
my $previous = $read->();
{
    no warnings 'redefine';
    local *MyFrame::_choose_iss_save_as = sub { $alternate };
    $response = Wx::wxNO(); 
    ok($perform->(1),'Save As saves generated text to alternate location');
}
is($read->(),$previous,'Save As preserves original file');
ok(-f $alternate,'alternate script exists');
unlike($read->($alternate),qr/skipifsilent unchecked/,'alternate script contains updated setting');
is($frame->{_iss_saved_path},$alternate,'subsequent build uses chosen save path');
# Reproduce a migrated .wxp whose Martha.mk exists but has no saved ownership
# fingerprint. Exercise the actual build entry handler without running a
# second expensive pack operation in this dialog test.
my $make = File::Spec->catfile($dir,'Martha.mk');
App::Martha::FileOps::write_bytes($make,"all:\n\t\@echo old\n",'');
$frame->{_makefile_saved_path} = $make;
delete $frame->{_generated_recipe_hash};
$frame->{_pending_makefile} = '';
for my $dashboard (0,1) {
    local $frame->{_package_operation} = $dashboard ? { endpoint=>'installer' } : undef;
    no warnings 'redefine';
    my $scanned = 0;
    local *MyFrame::_scan_project = sub { is($_[1],'build','regenerate inside build action'); ++$scanned; return 1 };
    local *MyFrame::run_makefile_file = sub { die 'Old unverified Makefile must not run implicitly' };
    local *MyFrame::_message_box = sub { die "Unexpected blocking dialog: $_[0]" };
    ok($frame->_build_project_exe,'older project continues to the normal generation/overwrite flow');
    is($scanned,1,'a single generation requested');
}
is(App::Martha::FileOps::read_bytes($make),"all:\n\t\@echo old\n",'old Makefile is preserved pending overwrite review');
my $project = File::Spec->catfile($dir,'app.wxp');
$frame->{_overwrite_installer} = 1;
ok($frame->_save_project_to_path($project,1),'project saved with its two overwrite preferences');
my $saved = App::Martha::ProjectFormat::parse(App::Martha::FileOps::read_bytes($project));
$frame->_reset_project;
ok(!$frame->{_overwrite_makefile} && !$frame->{_overwrite_installer},'new project does not inherit overwrite consent');
$frame->_apply_project_state($saved,$project);
ok($frame->{_overwrite_makefile} && $frame->{_overwrite_installer},'reopened project restores its consent');
done_testing;
$frame->Destroy;
