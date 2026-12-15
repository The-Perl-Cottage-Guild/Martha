package App::Martha::DiskSpace;

use strict;
use warnings;
use Encode qw(encode);
use File::Basename qw(dirname);
use File::Spec;

sub available {
    my ($path) = @_;
    return unless $^O eq 'MSWin32' && defined($path) && length($path);
    my $directory = File::Spec->rel2abs($path);
    while (!-d $directory) {
        my $parent = dirname($directory);
        return if $parent eq $directory;
        $directory = $parent;
    }
    require Win32::API;
    my $query = Win32::API->new('kernel32', 'GetDiskFreeSpaceExW', 'PPPP', 'I')
        or die "GetDiskFreeSpaceExW is unavailable: $^E\n";
    $directory =~ tr{/}{\\};
    $directory .= '\\' if $directory =~ /\A\\\\[^\\]+\\[^\\]+\z/;
    my $wide = encode('UTF-16LE', "$directory\0");
    my $available = "\0" x 8;
    return unless $query->Call($wide, $available, 0, 0);
    return unpack('Q<', $available);
}

sub disk_full_message {
    my ($line) = @_;
    return unless $line =~ /\b(?:no space left on device|not enough space on (?:the )?disk|disk (?:is )?full)\b/i;
    $line =~ s/\s+\z//;
    return $line;
}

1;
