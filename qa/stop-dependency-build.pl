use strict;
use warnings;
use Wx;
use Test::More;
use File::Spec;
use Cwd qw(abs_path);

my ($script, $work) = @ARGV;
open my $file, '<', $script or die $!;
my $gui = do { local $/; <$file> };
die 'Missing entry point' unless $gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/;
eval $gui or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
my $root = abs_path($work);
my $fake = File::Spec->catfile($root, 'cpanm-fixture.pl');
open my $fixture, '>', $fake or die $!;
print {$fixture} <<'FIXTURE';
use strict;
use warnings;
if (($ARGV[0] // '') eq '--version') { exit 0; }
if (($ARGV[0] // '') eq 'child') {
    open my $fh, '>', $ENV{MARTHA_TEST_CHILD} or die $!;
    print {$fh} "$$\n";
    close $fh;
    sleep 20;
    print "Fixture child completed naturally\n";
    exit 0;
}
system {$^X} $^X, $0, 'child';
FIXTURE
close $fixture;
local $ENV{PERL_CPANM_HOME} = $root;
local $ENV{MARTHA_TEST_CHILD};
my $entry = File::Spec->catfile($root, 'project.pl');
open my $source, '>', $entry or die $!;
print {$source} "print 1;\n";
close $source;
$frame->_use_perl_script($entry);
my $env = {name => 'Cancellation fixture', perl => $^X, tools => {cpanm => $fake}};

for my $action ('title bar', 'button') {
    $ENV{MARTHA_TEST_CHILD} = File::Spec->catfile($root, "child-$action.pid");
    my ($pressed, $closed, $copied_during, $copied_after, $clipboard);
    my $main_log = $frame->{txt_cmd_io}->GetValue;
    no warnings 'redefine';
    local *MyFrame::_copy_text = sub { $clipboard = $_[1]; };
    my $timer = Wx::Timer->new($frame);
    Wx::Event::EVT_TIMER($frame, $timer, sub {
        my ($dialog) = grep { $_->isa('Wx::Dialog') && $_->GetTitle eq 'Dependency Install Output' }
            $frame->GetChildren;
        return unless $dialog;
        my $button = $dialog->FindWindow(Wx::wxID_CLOSE());
        my ($output) = grep { $_->isa('Wx::TextCtrl') } $dialog->GetChildren;
        my ($copy) = grep { $_->isa('Wx::Button') && $_->GetLabel =~ /^&?Copy All Output$/ } $dialog->GetChildren;
        my $copy_log = sub {
            my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $copy->GetId);
            $event->SetEventObject($copy);
            $copy->GetEventHandler->ProcessEvent($event);
            return $clipboard;
        };
        if (!$pressed && -s $ENV{MARTHA_TEST_CHILD} && $output->GetValue =~ /cpanm-fixture[.]pl/) {
            $copied_during = $copy_log->();
            $pressed = 1;
            if ($action eq 'title bar') {
                $dialog->Close;
            } else {
                my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $button->GetId);
                $event->SetEventObject($button);
                $button->GetEventHandler->ProcessEvent($event);
            }
        }
        if ($button->GetLabel eq 'Close' && $button->IsEnabled) {
            $closed = 1;
            $copied_after = $copy_log->();
            $dialog->Close;
        }
    });
    $timer->Start(50);
    my $after = $frame->_install_project_dependencies($env, {},
        {module => 'Martha::CancellationFixture', required => '0', state => 'Missing'});
    $timer->Stop;
    ok($pressed, "$action requested a stop while the fixture child was running");
    is($closed ? 1 : 0, $action eq 'button' ? 1 : 0, "$action handles the output dialog as intended");
    ok(!defined $after, "$action reports cancellation");
    like($copied_during // '', qr/cpanm-fixture[.]pl/, "$action can copy the live dependency output");
    is($frame->{txt_cmd_io}->GetValue, $main_log, "$action leaves Makefile output untouched");
    if ($action eq 'button') {
        like($copied_after // '', qr/\[cpanm\] Build stopped/, 'the stopped build log remains available to copy');
        unlike($copied_after // '', qr/Fixture child completed naturally/, 'Stop Build stopped the child before its natural exit');
    }
    ok($frame->IsShown, 'Martha stays open');
}
done_testing;
$frame->Destroy;
