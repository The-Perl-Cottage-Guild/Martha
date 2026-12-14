package App::Martha::Platform;

use strict;
use warnings;
use File::Spec;
use File::Basename qw(dirname);

sub launch_editor {
    my ($path) = @_;
    return 'The saved Makefile is missing.' unless -f $path;
    if ($^O eq 'MSWin32') {
        my $editor = File::Spec->catfile($ENV{SystemRoot} // 'C:\Windows', 'System32', 'notepad.exe');
        my $pid = system { $editor } 1, $editor, File::Spec->rel2abs($path);
        return $pid > 0 ? '' : "Could not open Notepad: $!";
    }
    return 'Open the saved Makefile in your text editor.';
}

sub launch_tool {
    my ($env, $tool, $path) = @_;
    return 'The file is missing.' if defined($path) && !-f $path;
    my $script = $env->{tools}{$tool};
    return "The $tool launcher is missing." unless $script && -f $script;
    require Win32::Process;
    my @files = ($env->{perl}, $script);
    push @files, File::Spec->rel2abs($path) if defined $path;
    # These arguments are all Windows file paths and cannot contain a quote.
    return 'Invalid editor path.' if grep { /["\r\n\0]/ } @files;
    my @args = @files;
    if ($tool eq 'kephra') {
        # Kephra 0.406 expects its preferences directory to exist on exit.
        require App::Martha;
        my $release = App::Martha::release_label();
        my $prepare = 'my $dir=File::Spec->catdir(File::HomeDir->my_home,q(.config),q(kephra));'
            . ' File::Path::make_path($dir);'
            . ' open STDERR,q(>),File::Spec->catfile($dir,q(martha-launch.log)) or die $!;'
            . " print STDERR q($release), chr(10);"
            . ' local $0=shift; do $0; die $@ if $@;';
        splice @args, 1, 0, qw(-MFile::Path -MFile::Spec -MFile::HomeDir), '-e', $prepare, '--';
    }
    my $command = join ' ', map { qq{"$_"} } @args;
    local $ENV{PATH} = join(';', @{$env->{dllSearchDirs}}, $ENV{PATH} // '');
    local @ENV{qw(PERL5LIB PERL5OPT PERLLIB)};
    my $process;
    my $flags = $tool eq 'pvim' ? Win32::Process::CREATE_NEW_CONSOLE() : 0x08000000; # CREATE_NO_WINDOW
    return Win32::Process::Create($process, $env->{perl}, $command, 0, $flags, dirname($env->{perl}))
        ? '' : "Could not open $tool: $^E";
}

sub launch_custom_editor {
    my ($editor, $path) = @_;
    return 'The editor executable is missing.' unless -f $editor && $editor =~ /\.exe\z/i;
    return 'The file is missing.' unless -f $path;
    my $pid = system { $editor } 1, $editor, File::Spec->rel2abs($path);
    return $pid > 0 ? '' : "Could not open the editor: $!";
}

1;
