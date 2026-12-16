package App::Martha::FileOps;
use strict;
use warnings;
use File::Temp qw(tempfile);
use File::Basename qw(dirname);
use File::Copy qw(copy);
use Digest::SHA qw(sha256_hex);
use Encode ();
use Fcntl qw(:flock);
use Errno qw(ENOENT);
use Cwd qw(abs_path);
use IO::Handle ();
use File::Spec;

# Missing is distinct from empty and from unreadable.
sub fingerprint {
    my ($path) = @_;
    my @stat = lstat $path;
    unless (@stat) {
        return '' if $! == ENOENT;
        die "Cannot inspect $path: $!\n";
    }
    die "Not a regular file: $path\n" if -l _ || !-f _;
    open my $fh, '<:raw', $path or die "Cannot read $path: $!\n";
    my $hash = Digest::SHA->new(256)->addfile($fh)->hexdigest;
    close $fh or die "Cannot close $path: $!\n";
    return $hash;
}

sub _publish {
    my ($from, $to, $replace) = @_;
    if ($^O eq 'MSWin32') {
        require Win32::API;
        my $move = Win32::API->new('kernel32', 'MoveFileExW', 'PPI', 'I')
            or die "Cannot bind Windows MoveFileExW: $^E\n";
        my @paths = map { Encode::encode('UTF-16LE', File::Spec->rel2abs($_) . "\0") } ($from, $to);
        $move->Call(@paths, 8 | ($replace ? 1 : 0))
            or die "Cannot replace $to: $^E\n";
    } elsif ($replace) {
        rename $from, $to or die "Cannot replace $to: $!\n";
    } else {
        # Atomic no-clobber publication on the same volume.
        link $from, $to or die "Cannot create $to: $!\n";
        unlink $from or warn "Published $to; staging file remains at $from: $!\n";
    }
}

sub _lock {
    my ($path) = @_;
    my $parent = abs_path(dirname($path)) // die "Cannot resolve destination folder: $path\n";
    my (undef, undef, $name) = File::Spec->splitpath($path);
    my $key = File::Spec->catfile($parent, $name);
    $key = lc $key if $^O eq 'MSWin32';
    my $lockpath = File::Spec->catfile(File::Spec->tmpdir, 'martha-write-' . sha256_hex(Encode::encode('UTF-8',$key)) . '.lock');
    open my $lock, '>>', $lockpath or die "Cannot open write lock: $!\n";
    flock($lock, LOCK_EX | LOCK_NB) or die "Another Martha operation is writing $path; retry later.\n";
    return $lock;
}

sub read_bytes {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "Cannot read $path: $!\n";
    my $bytes = '';
    while (1) {
        my $n = read($fh, my $buffer, 65536);
        die "Cannot read $path: $!\n" unless defined $n;
        last unless $n;
        $bytes .= $buffer;
    }
    close $fh or die "Cannot close $path: $!\n";
    return $bytes;
}

sub promote {
    my ($candidate, $path, $expected, $force) = @_;
    my $lock = _lock($path);
    die "No destination fingerprint supplied\n" unless defined $expected;
    my $hash = fingerprint($candidate);
    die "Candidate is absent: $candidate\n" unless length $hash;
    die "Destination changed; review before saving: $path\n" unless fingerprint($path) eq $expected;
    return $hash if $expected eq $hash && !$force;
    my $backup;
    if (length $expected) {
        my ($fh, $name) = tempfile('.martha-recovery-XXXXXX', DIR => dirname($path), UNLINK => 0);
        $backup = $name;
        close $fh or die "Cannot close recovery file $backup: $!\n";
        copy($path, $backup) && fingerprint($backup) eq $expected
            or die "Cannot verify recovery copy $backup; destination not replaced\n";
    }
    my $ok = eval {
        die "Destination changed; review before replacing $path\n" unless fingerprint($path) eq $expected;
        _publish($candidate, $path, length($expected));
        die "Published bytes do not match candidate\n" unless fingerprint($path) eq $hash;
        1;
    };
    unless ($ok) {
        my $err = $@;
        if ($backup) {
            my $unchanged = eval { fingerprint($path) eq $expected };
            if ($unchanged) { unlink $backup; }
            else {
                my $absent = eval { fingerprint($path) eq '' };
                if ($absent) {
                    my $restored = eval { _publish($backup, $path, 0); fingerprint($path) eq $expected };
                    if ($restored) { $err .= "Previous file restored: $path\n"; }
                    else { $err .= "Recovery needed: inspect $backup and $path\n"; }
                } else {
                    $err .= "Previous bytes preserved at $backup\n";
                }
            }
        }
        die $err;
    }
    unlink $backup or warn "Recovery copy retained at $backup: $!\n" if $backup;
    return $hash;
}

sub _write_candidate {
    my ($fh, $candidate, $text) = @_;
    binmode($fh) && print {$fh} $text or die "Cannot write $candidate: $!\n";
    $fh->flush or die "Cannot flush $candidate: $!\n";
    close $fh or die "Cannot close $candidate: $!\n";
}
sub write_bytes {
    my ($path, $text, $expected) = @_;
    $text = '' unless defined $text;
    $text = Encode::encode('UTF-8', $text) if utf8::is_utf8($text);
    $expected = fingerprint($path) unless defined $expected;
    my ($fh, $candidate) = tempfile('.martha-write-XXXXXX', DIR => dirname($path), UNLINK => 0);
    my $ok = eval {
        _write_candidate($fh, $candidate, $text);
        die "Staged bytes differ from intended content\n" unless fingerprint($candidate) eq sha256_hex($text);
        promote($candidate, $path, $expected);
    };
    my $err = $@;
    close $fh if defined fileno($fh);
    unlink $candidate if -e $candidate;
    die $err unless $ok;
    return $ok;
}

1;
