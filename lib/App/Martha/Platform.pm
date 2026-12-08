package App::Martha::Platform;

use strict;
use warnings;
use File::Spec;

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

1;
