use strict;
use warnings;
use Test::More;
use Wx;
use File::Temp qw(tempdir);
use JSON::PP;
use Archive::Zip ();
use File::Path qw(make_path);
use File::Spec;

my $installed = shift or die 'Expected installed Martha script';
open my $file, '<', $installed or die $!;
my $gui = do { local $/; <$file> };
die "Missing app entry point" unless $gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/;
eval $gui or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
my $dir = tempdir(CLEANUP => 1);
my $project = "$dir/publisher.wxp";

sub set_publisher {
    my ($name) = @_;
    no warnings 'redefine';
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        is($dialog->GetTitle, 'Preferences', 'global preferences dialog');
        my @fields = grep { $_->isa('Wx::TextCtrl') } $dialog->GetChildren;
        is(scalar @fields, 3, 'publisher is the third preferences field');
        $fields[2]->SetValue($name);
        return Wx::wxID_OK();
    };
    $frame->show_preferences(undef);
}

set_publisher('Default Publisher');
is(($frame->_collect_iss_values)[3], 'Default Publisher', 'initial project inherits publisher');
is($frame->_project_state_hash->{iss_fields}{app_publisher}, '', 'global choice stays outside the project');
$frame->{iss_app_publisher}->SetValue('Project Publisher');
my $saved = encode_json($frame->_project_state_hash);
is(($frame->_collect_iss_values)[3], 'Project Publisher', 'project override takes precedence');
$frame->_reset_project;
is(($frame->_collect_iss_values)[3], 'Default Publisher', 'new project inherits default again');
$frame->_apply_project_state(decode_json($saved), $project);
is(($frame->_collect_iss_values)[3], 'Project Publisher', 'existing project restores override');
set_publisher('Updated Publisher');
is(($frame->_collect_iss_values)[3], 'Project Publisher', 'global edits preserve project override');
$frame->{iss_app_publisher}->SetValue('');
is(($frame->_collect_iss_values)[3], 'Updated Publisher', 'clearing override restores inheritance');
set_publisher('');
is(($frame->_collect_iss_values)[3], '', 'global publisher can be cleared');
$frame->_use_perl_script(File::Spec->rel2abs('share/roundtrip/app.pl'));
set_publisher('Installer Default');
$frame->{notebook_1}->SetSelection(2);
$frame->generate_iss_preview(undef);
like($frame->_iss_preview_text, qr/^#define MyAppPublisher "Installer Default"$/m, 'generated script contains global publisher');
$frame->{iss_app_publisher}->SetValue('Installer Override');
$frame->generate_iss_preview(undef);
like($frame->_iss_preview_text, qr/^#define MyAppPublisher "Installer Override"$/m, 'generated script contains project publisher');
my $appid = $frame->{iss_appid}->GetValue;
ok(length $appid, 'preview assigns an installer ID');
$frame->{iss_app_version}->SetValue('1.1.0');
{
    no warnings 'redefine';
    my $warned;
    local *MyFrame::_message_box = sub {
        $warned = $_[0];
        return Wx::wxNO();
    };
    $frame->compile_iss_file(undef);
    like($warned, qr/script version is 1\.0\.0.*project version is 1\.1\.0/, 'warns before compiling stale version');
}
$frame->generate_iss_preview(undef);
is($frame->{iss_appid}->GetValue, $appid, 'version bump keeps installer identity');
like($frame->_iss_preview_text, qr/^OutputBaseFilename=app-1\.1\.0-setup$/m, 'versioned setup filename advances');

my $source = File::Spec->catfile($dir, 'source.pl');
ok($frame->_write_text_file($source, 'print qq(source started\\n);'), 'write source test');
$frame->_use_perl_script($source);
$frame->_test_project_source();
my $deadline = time + 30;
while (time < $deadline && $frame->{package_output}->GetValue !~ /\[source done\]/) {
    $frame->_drain_worker_queue();
    select undef, undef, undef, 0.1;
}
like($frame->{package_output}->GetValue, qr/source started.*\[source done\] exit_code=0/s,
    'Package Application captures source output and status');

my $dist = $frame->_configured_dist_path();
my $exe = $frame->_built_exe_path();
make_path($dist);
ok($frame->_write_text_file($exe, 'known packed payload'), 'write stand-in for EXE from make');
ok($frame->_write_text_file(File::Spec->catfile($dist, 'stale.txt'), 'stale'), 'write unrelated dist file');
$frame->_mark_makefile_run_complete(0);
$frame->_export_portable_zip();
my $zip = Archive::Zip->new();
my $name = $frame->_configured_exe_name();
(my $base = $name) =~ s/\.exe\z//i;
my $zip_path = File::Spec->catfile($frame->_configured_release_path(), "$base-1.1.0-portable.zip");
is($zip->read($zip_path), Archive::Zip::AZ_OK(), 'portable ZIP can be opened');
is_deeply([$zip->memberNames], [$name], 'portable ZIP contains only the built EXE');
is($zip->contents($name), 'known packed payload', 'portable ZIP preserves the built EXE bytes');
ok(!eval { $frame->_export_portable_zip(); 1 }, 'existing portable ZIP is protected');
done_testing;
$frame->Destroy;
