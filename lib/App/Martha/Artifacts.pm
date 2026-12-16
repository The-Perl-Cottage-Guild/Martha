package App::Martha::Artifacts;
use strict;
use warnings;
use File::Spec;
use File::Basename qw(dirname basename);
use File::Temp qw(tempdir tempfile);
use File::Path qw(make_path);
use App::Martha::FileOps ();

sub stage {
    my ($target) = @_;
    die "No artifact target specified\n" unless length($target // '');
    $target = File::Spec->rel2abs($target);
    my $parent = dirname($target);
    make_path($parent) unless -d $parent;
    my $expected = App::Martha::FileOps::fingerprint($target);
    my $dir = tempdir('martha-build-XXXXXX', DIR => $parent, CLEANUP => 0);
    return { dir => $dir, candidate => File::Spec->catfile($dir, basename($target)), target => $target,
        expected => $expected };
}

sub capture_inputs {
    my (@paths) = @_;
    my %hashes;
    for my $path (@paths) {
        die "Missing build input: $path\n" unless length($path // '');
        my $hash = App::Martha::FileOps::fingerprint($path);
        die "Missing build input: $path\n" unless $hash;
        $hashes{$path} = $hash;
    }
    return \%hashes;
}
sub verify_inputs {
    my ($hashes) = @_;
    for my $path (sort keys %$hashes) {
        die "Build input changed: $path\n" unless App::Martha::FileOps::fingerprint($path) eq $hashes->{$path};
    }
    return 1;
}
# Keep script location semantics, but give managed compiler a private,
# frozen copy. The reviewed original and copy are both fingerprinted.
sub freeze_script {
    my ($source, $bytes, $suffix) = @_;
    my ($fh, $copy) = tempfile('.martha-script-XXXXXX', SUFFIX => $suffix // '.iss', DIR => dirname($source), UNLINK => 0);
    close $fh or die "Cannot close compiler script staging file: $!\n";
    App::Martha::FileOps::write_bytes($copy, $bytes, App::Martha::FileOps::fingerprint($copy));
    return $copy;
}

sub pe_subsystem {
    my ($path) = @_;
    return unless -f $path;
    open my $fh, '<:raw', $path or return;
    my ($dos, $pe);
    return unless (read($fh, $dos, 64) // 0) == 64 && substr($dos, 0, 2) eq 'MZ';
    my $offset = unpack('V', substr($dos,60,4));
    return unless $offset >= 64 && seek($fh, $offset, 0);
    return unless (read($fh, $pe, 94) // 0) == 94 && substr($pe,0,4) eq "PE\0\0";
    return unless unpack('v', substr($pe,24,2)) == 0x10b || unpack('v', substr($pe,24,2)) == 0x20b;
    return unpack('v', substr($pe,92,2));
}

sub publish {
    my ($stage, $subsystem, $force) = @_;
    my $actual = pe_subsystem($stage->{candidate});
    die "Missing or invalid candidate $stage->{candidate}\n"
        unless defined($actual) && (defined($subsystem) ? $actual == $subsystem : $actual == 2 || $actual == 3);
    opendir my $dh, $stage->{dir} or die "Cannot inspect candidate directory: $!\n";
    my @files = grep { $_ ne '.' && $_ ne '..' } readdir $dh;
    closedir $dh;
    die "Unexpected build outputs in $stage->{dir}\n"
        unless @files == 1 && $files[0] eq basename($stage->{candidate});
    my $hash = App::Martha::FileOps::promote($stage->{candidate}, $stage->{target}, $stage->{expected}, $force);
    unlink $stage->{candidate} if -f $stage->{candidate}; # identical candidate
    rmdir $stage->{dir} or warn "Staging directory retained: $stage->{dir}\n";
    return $hash;
}

sub standalone_build {
    my ($make, $recipe, $target, $subsystem) = @_;
    my $stage = stage($target);
    my $ok = eval {
        system {$make} $make, '-f', $recipe, 'martha-candidate', "STAGED=$stage->{candidate}";
        die "Candidate build failed (status $?)\n" if $?;
        publish($stage, $subsystem);
        1;
    };
    die "$@Candidate directory: $stage->{dir}\n" unless $ok;
    return 1;
}

1;
