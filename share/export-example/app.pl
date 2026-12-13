use strict;
BEGIN {
    if (@ARGV == 2 && $ARGV[0] eq '--smoke-test') {
        open STDERR, '>', "$ARGV[1].error" or die "Cannot open startup log: $!\n";
    }
}
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp ();
use PAR;
use if $^O eq "MSWin32", "Wx::Perl::Packager";
use Wx qw(wxEVT_COMMAND_BUTTON_CLICKED);
use Demo::Frame;

my $image = "$FindBin::Bin/share/images/logo.png";
my $temp;
if ($ENV{PAR_TEMP}) {
    $temp = File::Temp->newdir(CLEANUP => 1);
    $image = "$temp/logo.png";
    my $bytes = PAR::read_file('share/images/logo.png') // die "Missing embedded logo.png\n";
    open my $file, '>:raw', $image or die "Cannot write $image: $!\n";
    print {$file} $bytes or die "Cannot write $image: $!\n";
    close $file or die "Cannot close $image: $!\n";
}

my $app = Wx::SimpleApp->new;
Wx::InitAllImageHandlers();
my $frame = Demo::Frame->new($image);
$app->SetTopWindow($frame);
$frame->Show(1);
if (@ARGV == 2 && $ARGV[0] eq '--smoke-test') {
    my $event = Wx::CommandEvent->new(wxEVT_COMMAND_BUTTON_CLICKED, $frame->{button}->GetId);
    $event->SetEventObject($frame->{button});
    $frame->{button}->GetEventHandler->ProcessEvent($event);
    die "Click handler failed\n" unless $frame->{status}->GetLabel eq 'Clicked once';
    open my $proof, '>', $ARGV[1] or die "Cannot write test result: $!\n";
    print {$proof} $frame->GetTitle, "\n";
    close $proof or die "Cannot close test result: $!\n";
    $frame->Destroy;
    exit 0;
} else {
    $app->MainLoop;
}
