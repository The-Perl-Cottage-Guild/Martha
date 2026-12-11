use strict;
use warnings;
use Wx;
use Test::More;
use File::Basename qw(dirname);
use File::Spec;
use File::Temp qw(tempdir);
use Time::HiRes qw(sleep time);
use Cwd qw(abs_path);

my ($script, $override, $relocated) = @ARGV;
open my $file, '<', $script or die $!;
my $gui = do { local $/; <$file> };
die "Missing app entry point" unless $gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/;
eval $gui or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
my $config = MyFrame::_preferences_config();
my $saved = $config->Read('ISCC', '');

sub prefs {
    my ($path) = @_;
    no warnings 'redefine';
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        is($dialog->GetTitle, 'Preferences', 'compiler override uses global Preferences');
        my @fields = grep { $_->isa('Wx::TextCtrl') } $dialog->GetChildren;
        $fields[1]->SetValue($path);
        return Wx::wxID_OK();
    };
    $frame->show_preferences(undef);
}
prefs('');

my $tabs = $frame->{inno_pages};
is_deeply([map { $tabs->GetPageText($_) } 0 .. $tabs->GetPageCount - 1],
    ['Installer', 'Branding', 'About'], 'About sits beside Branding');
$frame->{notebook_1}->SetSelection(2);
$tabs->SetSelection(2);

my $bundle = MyFrame::_inno_bundle();
my ($actual, $new_root) = map { lc abs_path($_) } ($bundle->{compiler}, $relocated);
tr{\\}{/} for ($actual, $new_root);
like($actual, qr/^\Q$new_root\E\//,
    'bundled compiler resolved from the relocated folder');
my @items = $frame->{inno_about_tab}->GetChildren;
my @labels = map { $_->GetLabel } grep { $_->can('GetLabel') } @items;
ok(scalar grep($_ eq "Bundled Inno Setup $bundle->{version}", @labels), 'About shows the metadata version');
ok(scalar grep(/Copyright .* Jordan Russell/, @labels), 'Jordan Russell copyright');
ok(scalar grep(/Copyright .* Martijn Laan/, @labels), 'Martijn Laan copyright');
my ($url) = map { $_->GetURL } grep { $_->isa('Wx::HyperlinkCtrl') } @items;
is($url, 'https://jrsoftware.org/inno-setup/', 'official website');

my ($button) = grep { $_->isa('Wx::Button') && $_->GetLabel eq 'View License' } @items;
{
    no warnings 'redefine';
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        is($dialog->GetTitle, 'Inno Setup License', 'View License opens its viewer');
        my ($text) = grep { $_->isa('Wx::TextCtrl') } $dialog->GetChildren;
        my $shown = $text->GetValue;
        my $expected = $frame->_read_text_file($bundle->{license});
        $_ =~ s/\r\n/\n/g for $shown, $expected;
        is($shown, $expected, 'viewer contains the complete local license');
        return Wx::wxID_OK();
    };
    my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $button->GetId);
    $event->SetEventObject($button);
    ok($button->GetEventHandler->ProcessEvent($event), 'View License button is wired');
}

my $work = tempdir('Martha Compile XXXXXXXX', TMPDIR => 1, CLEANUP => 1);
my $source = File::Spec->catfile($work, 'example.pl');
open my $example, '>', $source or die $!;
print {$example} "print qq(example\\n);\n";
close $example;
$frame->_use_perl_script($source);
my $iss = File::Spec->catfile($work, 'test.iss');
$frame->{_iss_saved_path} = $iss;

sub compile_with {
    my ($expected, $output, $version) = @_;
    $frame->{iss_app_version}->SetValue('1.0');
    $frame->_set_preview_text(<<"ISS");
[Setup]
AppName=Martha Bundle Test
AppVersion=1.0
DefaultDirName={localappdata}\\MarthaBundleTest
PrivilegesRequired=lowest
OutputDir=.
OutputBaseFilename=$output
ISS
    $frame->compile_iss_file(undef);
    my $deadline = time() + 60;
    while ($frame->{_installer_build_in_progress} && time() < $deadline) {
        $frame->_drain_worker_queue;
        sleep 0.1;
    }
    my $log = $frame->{txt_cmd_io}->GetValue;
    is($frame->{_iss_last_compile_exit}, 0, "compiled $output") or diag $log;
    ok(-s File::Spec->catfile($work, "$output.exe"), "created $output.exe");
    like($log, qr/\Q[iss] ISCC.exe=$expected\E/, 'build log identifies selected compiler');
    like($log, qr/\QInno Setup \E.*\Q$version\E/i, 'build log contains the compiler version');
}
compile_with($bundle->{compiler}, 'bundled', $bundle->{version});
prefs($override);
compile_with($override, 'override', $bundle->{version});
prefs('');
is((MyFrame::_selected_inno_compiler())[0], $bundle->{compiler}, 'clearing override restores bundled compiler');
$config = MyFrame::_preferences_config();
$config->Write('ISCC', $saved);
$config->Flush;
done_testing;
$frame->Destroy;
