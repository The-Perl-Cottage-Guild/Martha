use strict;
use warnings;
use Test::More;
use Wx;
use File::Temp qw(tempdir);
use JSON::PP;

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
done_testing;
$frame->Destroy;
