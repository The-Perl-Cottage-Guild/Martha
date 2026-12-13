use strict;
use warnings;
use Wx;
use Test::More;
use File::Spec;
use File::HomeDir;
use Time::HiRes qw(sleep);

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

require Win32::API;
require App::Martha::Platform;
my $find = Win32::API->new('user32', 'HWND FindWindowA(LPCSTR lpClassName, LPCSTR lpWindowName)')
    or die 'FindWindowA unavailable';
my $close = Win32::API->new('user32', 'BOOL PostMessageA(HWND hWnd, UINT Msg, WPARAM wParam, LPARAM lParam)')
    or die 'PostMessageA unavailable';
my $path = File::Spec->catfile($work, 'Editor proof Makefile');
my $recipe = "all:\n\t\@echo ok\n";
ok($frame->_write_text_file($path, $recipe), 'Create a spaced path with a Makefile recipe');
is(App::Martha::Platform::launch_tool($after->{env}, 'kephra', $path), '', 'Launch Kephra with the path');
my $window;
my $deadline = time + 25;
until ($window || time > $deadline) {
    $window = $find->Call(0, "$path - Kephra");
    sleep 0.2 unless $window;
}
ok($window, 'Kephra opened the specified file');
unless ($window) {
    my $log = File::Spec->catfile(File::HomeDir->my_home, '.config', 'kephra', 'martha-launch.log');
    if (open my $input, '<', $log) {
        diag(do { local $/; <$input> });
    } else {
        diag("Kephra did not write $log: $!");
    }
    my $powershell = File::Spec->catfile($ENV{SystemRoot}, qw(System32 WindowsPowerShell v1.0 powershell.exe));
    system {$powershell} $powershell, '-NoProfile', '-Command',
        'Get-Process perl* | Format-Table -AutoSize Id,MainWindowTitle';
}
if ($window) {
    $close->Call($window, 0x0010, 0, 0);
    $deadline = time + 10;
    while ($find->Call(0, "$path - Kephra") && time <= $deadline) { sleep 0.2 }
    ok(!$find->Call(0, "$path - Kephra"), 'Kephra closed');
}
$frame->Destroy;
done_testing;
