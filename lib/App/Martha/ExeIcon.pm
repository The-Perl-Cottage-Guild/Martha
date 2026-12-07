package App::Martha::ExeIcon;

use strict;
use warnings;
use File::Basename qw(dirname);
use File::Copy qw(copy);
use File::Temp qw(tempdir);

sub _pe_image_end {
    my ($bytes) = @_;
    die "Expected a Windows PE image\n" unless length($bytes) >= 64 && substr($bytes, 0, 2) eq 'MZ';
    my $pe = unpack('V', substr($bytes, 60, 4));
    die "Invalid PE header\n" unless $pe + 24 <= length($bytes) && substr($bytes, $pe, 4) eq "PE\0\0";
    my ($count, $optional_size) = unpack('vx12v', substr($bytes, $pe + 6, 16));
    my $sections = $pe + 24 + $optional_size;
    die "Invalid PE sections\n" unless $count && $optional_size >= 64 && $sections + 40 * $count <= length $bytes;
    my $end = unpack('V', substr($bytes, $pe + 24 + 60, 4));
    for my $index (0 .. $count - 1) {
        my ($size, $start) = unpack('VV', substr($bytes, $sections + 40 * $index + 16, 8));
        $end = $start + $size if $size && $start + $size > $end;
    }
    die "Invalid PE image size\n" if $end < $sections + 40 * $count || $end > length $bytes;
    return $end;
}

sub apply {
    my ($exe, $ico, $rcedit) = @_;
    die "Select an existing .ico file\n" unless defined($ico) && $ico =~ /\.ico\z/i && -f $ico;
    die "Set MARTHA_RCEDIT to the full path to rcedit-x64.exe\n" unless defined($rcedit) && -f $rcedit;
    open my $input, '<:raw', $exe or die "Open $exe: $!\n";
    my $packed = do { local $/; <$input> };
    close $input;
    my $end = _pe_image_end($packed);
    my $payload = substr($packed, $end);
    die "Unrecognized PAR payload in $exe\n" unless $payload =~ /\nPAR\.pm\n\z/;

    # Update only the native shell. Resource editors can discard the PAR
    # overlay. Its offsets are relative to its own trailer.
    my $work = tempdir('martha-icon-XXXXXX', DIR => dirname($exe), CLEANUP => 1);
    my $image = "$work/loader.exe";
    open my $shell, '>:raw', $image or die "Write $image: $!\n";
    print {$shell} substr($packed, 0, $end) or die "Write $image: $!\n";
    close $shell or die "Close $image: $!\n";
    system { $rcedit } $rcedit, $image, '--set-icon', $ico;
    die "rcedit could not update the application icon (status $?)\n" if $? != 0;
    open my $output, '>>:raw', $image or die "Open $image: $!\n";
    print {$output} $payload or die "Restore PAR payload: $!\n";
    close $output or die "Close $image: $!\n";

    my $backup = "$work/original.exe";
    rename $exe, $backup or die "Move $exe: $!\n";
    unless (rename $image, $exe) {
        my $error = $!;
        unless (rename $backup, $exe) {
            copy($backup, $exe) or die "Replace $exe: $error. Restore failed: $!\n";
        }
        die "Replace $exe: $error\n";
    }
}

1;
