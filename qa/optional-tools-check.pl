use strict;
use warnings;
use Wx;
use Test::More;
use File::Spec;

my ($script, $work) = @ARGV;
open my $file, '<', $script or die $!;
my $gui = do { local $/; <$file> };
die 'Missing entry point' unless $gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/;
eval $gui or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
my $before = MyFrame::_editor_inventory();
ok($before->{versions}{pvim}, 'PVim is installed with its launcher');
ok(!$before->{versions}{kephra}, 'Kephra starts optional on a clean Perl');
my $timer = Wx::Timer->new($frame);
Wx::Event::EVT_TIMER($frame, $timer, sub {
    for my $child ($frame->GetChildren) {
        next unless $child->isa('Wx::Dialog') && $child->GetTitle eq 'Dependency Install Output';
        my $close = $child->FindWindow(Wx::wxID_CLOSE());
        $child->Close if $close->IsEnabled && $close->GetLabel eq 'Close';
    }
});
$timer->Start(75);
my $install = $frame->_install_project_dependencies($before->{env},
    {optional_tool => 1, verbose => 1}, {module => 'Kephra', required => '0.406', state => 'Missing'});
$timer->Stop;
is($install ? $install->{exit} : -1, 0, 'Martha optional install worker installed Kephra');
my $after = MyFrame::_editor_inventory();
ok($after->{versions}{kephra}, 'Kephra is loadable by the Strawberry host');
BAIL_OUT('Kephra did not install') unless $after->{versions}{kephra};

require App::Martha::Platform;
my $path = File::Spec->catfile($work, 'Editor proof Makefile');
my $recipe = "all:\n\t\@echo ok\n";
ok($frame->_write_text_file($path, $recipe), 'Create a spaced path with a Makefile recipe');
is(App::Martha::Platform::launch_tool($after->{env}, 'kephra', $path), '', 'Launch Kephra with the path');
my $powershell = File::Spec->catfile($ENV{SystemRoot}, qw(System32 WindowsPowerShell v1.0 powershell.exe));
local $ENV{MARTHA_EXPECTED_EDITOR_TITLE} = "$path - Kephra";
my $check = <<'POWERSHELL';
$deadline = (Get-Date).AddSeconds(25)
do {
    $editor = Get-Process perl -ErrorAction SilentlyContinue |
        Where-Object MainWindowTitle -eq $env:MARTHA_EXPECTED_EDITOR_TITLE |
        Select-Object -First 1
    if (!$editor) { Start-Sleep -Milliseconds 250 }
} until ($editor -or (Get-Date) -ge $deadline)
if (!$editor) {
    Get-Process perl | Format-Table -AutoSize Id, MainWindowTitle
    exit 1
}
if (!$editor.CloseMainWindow() -or !$editor.WaitForExit(10000)) { exit 2 }
exit 0
POWERSHELL
my $status = system {$powershell} $powershell, '-NoProfile', '-Command', $check;
is($status, 0, 'Kephra opened the requested file and closed');
if ($status) {
    require File::HomeDir;
    my $log = File::Spec->catfile(File::HomeDir->my_home, '.config', 'kephra', 'martha-launch.log');
    if (open my $input, '<', $log) {
        diag(do { local $/; <$input> });
    }
}
$frame->Destroy;
done_testing;
