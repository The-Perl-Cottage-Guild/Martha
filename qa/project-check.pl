use strict;
use warnings;
use File::Spec;
use JSON::PP;
use Wx;

my ($martha, $root, $expected_id) = @ARGV;
my ($iss, $saved) = map { File::Spec->catfile($root, $_) } qw(branding.iss saved.wxp);
my $script = File::Spec->catfile($root, 'application.pl');
my $main_loop = \&Wx::App::MainLoop;
{
    no warnings 'redefine';
    *Wx::App::MainLoop = sub {
        my ($app) = @_;
        my $window = $app->GetTopWindow;
        my $test_timer = Wx::Timer->new($window);
        Wx::Event::EVT_TIMER($window, $test_timer->GetId, sub {
            $test_timer->Stop;
            if ($expected_id) {
                die 'Martha did not default to the launching Perl' if $window->{_pcdem_environment_id};
                $window->{_pcdem_environment_id} = $expected_id;
                my $environment = $window->_pcdem_build_environment();
                die 'Wrong packaging tool' unless MyFrame::_pcdem_command($environment, 'wxpar', '--version')
                    =~ /wxpar\.bat/i;
            }
            my $baseline = {
                perl_script_path => $script, version => 3,
                makefile_fields => { exe => 'proof.exe', dist => 'dist', release => 'release' },
                iss_fields => { app_name => 'Martha Branding Proof', app_version => '1.0.0',
                    app_publisher => 'Martha QA', icon_path => 'setup.ico',
                    desktop_icon => 1, install_scope => 0, output_base => 'Martha Setup' },
                selected_tab => 2,
            };
            $window->_apply_project_state($baseline, $saved);
            die 'Old application icon changed' if $window->{art_app_icon}->GetValue;
            for my $key (qw(setup_icon start_icon desktop_icon)) {
                die "Missing old $key" unless $window->{"art_$key"}->GetValue eq 'setup.ico';
            }
            $window->{_pcdem_environment_id} = $expected_id if $expected_id;
            for my $key (qw(app_icon setup_icon start_icon desktop_icon)) {
                $window->{"art_$key"}->ChangeValue("$key.ico");
            }
            $window->{art_welcome}->ChangeValue('welcome.png');
            $window->{art_header}->ChangeValue('header.png');
            die 'Save failed' unless $window->_save_project_to_path($saved);
            open my $file, '<:raw', $saved or die $!;
            my $loaded = decode_json(do { local $/; <$file> });
            close $file;
            $window->_apply_project_state($loaded, $saved);
            die 'Application art did not persist' unless $window->{art_app_icon}->GetValue eq 'app_icon.ico';
            die 'Wrong environment' unless ($window->{_pcdem_environment_id} // '') eq ($expected_id // '');
            $window->{notebook_1}->SetSelection(2);
            $window->generate_iss_preview;
            my $text = $window->_iss_preview_text;
            die 'Missing setup branding' unless $text =~ /^SetupIconFile=.*setup_icon\.ico$/m;
            die 'Missing artwork' unless $text =~ /^WizardImageFile=.*welcome\.png$/m &&
                $text =~ /^WizardSmallImageFile=.*header\.png$/m;
            die 'Shortcut path not installed' unless $text =~ /IconFilename: "\{app\}\\branding\\start_icon\.ico"/ &&
                $text =~ /IconFilename: "\{app\}\\branding\\desktop_icon\.ico"/;
            die 'Unsafe default upgrade' unless $text =~ /^CloseApplications=yes$/m && $text !~ /taskkill/i;
            $window->{_iss_saved_path} = $iss;
            die 'Cannot save .iss' unless $window->_save_reviewed_iss($text, 1);
            print "Old project opened, branding choices saved and reloaded, installer preview verified.\n";
            $window->{art_setup_icon}->ChangeValue('');
            $window->{art_start_icon}->ChangeValue('');
            $window->{art_desktop_icon}->ChangeValue('');
            $window->generate_iss_preview;
            $text = $window->_iss_preview_text;
            die 'Default setup icon did not inherit app icon' unless $text =~ /^SetupIconFile=.*app_icon\.ico$/m;
            die 'Inherited shortcuts override icon' if $text =~ /IconFilename:/;
            print "One-icon defaults verified. Script with overrides: $iss\n";
            $window->{notebook_1}->SetSelection(4);
            if ($ENV{MARTHA_QA_SCREENSHOT}) {
                Wx::Yield();
                $window->Update();
                system('import', '-window', 'root', $ENV{MARTHA_QA_SCREENSHOT}) == 0 or die 'Screenshot failed';
            }
            $window->Close;
        });
        $test_timer->Start(300);
        return $main_loop->($app);
    };
}
do $martha;
die $@ if $@;
