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
    ['Installer', 'Branding'], 'Inno Setup shows only its working tabs');

my $bundle = MyFrame::_inno_bundle();
my ($actual, $new_root) = map { lc abs_path($_) } ($bundle->{compiler}, $relocated);
tr{\\}{/} for ($actual, $new_root);
like($actual, qr/^\Q$new_root\E\//,
    'bundled compiler resolved from the relocated folder');
my $license_item = $frame->{menu_inno_license} or die 'Missing Inno license menu entry';
{
    no warnings 'redefine';
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        is($dialog->GetTitle, 'Inno Setup License', 'Help opens the Inno license viewer');
        my @children = $dialog->GetChildren;
        my ($version) = grep { $_->isa('Wx::StaticText') } @children;
        is($version->GetLabel, "Bundled Inno Setup $bundle->{version}", 'license dialog shows the bundle version');
        my ($link) = grep { $_->isa('Wx::HyperlinkCtrl') } @children;
        is($link->GetURL, 'https://jrsoftware.org/inno-setup/', 'official website');

        my ($text) = grep { $_->isa('Wx::TextCtrl') } $dialog->GetChildren;
        my $shown = $text->GetValue;
        my $expected = $frame->_read_text_file($bundle->{license});
        $_ =~ s/\r\n/\n/g for $shown, $expected;
        is($shown, $expected, 'viewer contains the complete local license');
        like($shown, qr/Copyright .* Jordan Russell/, 'Jordan Russell copyright');
        like($shown, qr/Copyright .* Martijn Laan/, 'Martijn Laan copyright');
        return Wx::wxID_OK();
    };
    my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_MENU_SELECTED(), $license_item->GetId);
    $event->SetEventObject($frame->GetMenuBar);
    ok($frame->GetEventHandler->ProcessEvent($event), 'Help license item is wired');
}


my $work = tempdir('Martha Compile XXXXXXXX', TMPDIR => 1, CLEANUP => 1);
my $source = File::Spec->catfile($work, 'example.pl');
open my $example, '>', $source or die $!;
print {$example} "print qq(example\\n);\n";
close $example;
$frame->_use_perl_script($source);
$frame->{notebook_1}->SetSelection(2);
$tabs->SetSelection(0);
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
    {
        no warnings 'redefine';
        local *MyFrame::_message_box = sub {
            return Wx::wxNO() if $_[1] eq 'Choose Installer Script'; # explicitly compile custom text
            return Wx::wxYES() if $_[1] eq 'Custom installer script' || $_[1] eq 'Review Installer Changes';
            die "Unexpected compiler dialog: $_[0]";
        };
        $frame->compile_iss_file(undef);
    }
    my $deadline = time() + 60;
    while ($frame->{_installer_build_in_progress} && time() < $deadline) {
        $frame->_drain_worker_queue;
        sleep 0.1;
    }
    my $log = $frame->{txt_cmd_io}->GetValue;
    is($frame->{_manual_compile_exit}, 0, "compiled $output manually") or diag $log;
    my ($created) = grep { /[\\\/]\Q$output.exe\E\z/i } @{$frame->{_manual_installer_outputs} // []};
    ok($created && -s $created, "created $output.exe in private output folder");
    ok(!$frame->{_iss_has_compiled}, 'bare script cannot certify a project installer');
    ok(!-e File::Spec->catfile($work, "$output.exe"), 'manual compile did not publish to the source directory');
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
