package App::Martha::InteractiveLaunch;
use strict;
use warnings;
use File::Spec;

# Windows CreateProcess accepts a command line, not an argv array.
sub windows_arg {
    my ($arg) = @_;
    $arg =~ s/(\\*)"/$1$1\\"/g;
    $arg =~ s/(\\+)\z/$1$1/;
    return qq{"$arg"};
}
sub exe_request {
    my ($exe, $cwd, $console) = @_;
    return { program => $exe, command => windows_arg($exe), cwd => $cwd,
        argv => [$exe], flags => $console ? 0x00000010 : 0 };
}
sub source_request {
    my ($command, $cwd, $console) = @_;
    my $cmd = File::Spec->catfile($ENV{SystemRoot} // 'C:\\Windows', 'System32', 'cmd.exe');
    return { program => $cmd, command => windows_arg($cmd).' /d /s /c "'.$command.'"',
        argv => ['/bin/sh', '-c', $command], cwd => $cwd,
        flags => $console ? 0x00000010 : 0x08000000 };
}
sub launch {
    my ($spec) = @_;
    if ($^O eq 'MSWin32') {
        require Win32::Process;
        Win32::Process::Create(my $process, $spec->{program}, $spec->{command}, 0,
            $spec->{flags}, $spec->{cwd})
            or die "Could not start $spec->{program}: $^E\n";
        # The process handle closes on scope exit; the child continues.
        return 1;
    }
    # Non-Windows development/GUI testing: reap a short-lived intermediate
    # process, never the application it launches.
    require POSIX;
    my $pid = fork();
    die "Could not fork: $!\n" unless defined $pid;
    if (!$pid) {
        my $child = fork();
        POSIX::_exit(1) unless defined $child;
        POSIX::_exit(0) if $child;
        POSIX::setsid();
        chdir $spec->{cwd} or POSIX::_exit(126);
        open STDIN, '<', '/dev/null';
        open STDOUT, '>', '/dev/null';
        open STDERR, '>&', \*STDOUT;
        my @argv = @{$spec->{argv}};
        exec { $argv[0] } @argv or POSIX::_exit(127);
    }
    waitpid($pid, 0);
    die "Could not detach application.\n" if $?;
    return 1;
}
1;
