package App::Martha::PortableZip;
use strict;
use warnings;
use File::Spec;
use File::Basename qw(dirname);
use File::Temp qw(tempdir);
use Archive::Zip ();
use App::Martha::FileOps ();

# Keep candidates private until the caller revalidates the project on the main thread.
sub discard {
    my ($record) = @_;
    return unless $record && $record->{dir};
    for my $name ('candidate.zip', 'verified.exe') {
        my $path = File::Spec->catfile($record->{dir}, $name);
        unlink $path or warn "Cannot remove ZIP staging file $path: $!\n" if -e $path;
    }
    rmdir $record->{dir} or warn "Cannot remove ZIP staging directory $record->{dir}: $!\n";
}
sub stage {
    my ($exe, $filename, $path, $expected) = @_;
    my $fp = \&App::Martha::FileOps::fingerprint;
    die "EXE changed before ZIP creation.\n" unless length($expected // '') && $fp->($exe) eq $expected;
    die "ZIP destination already exists: $path\n" if length $fp->($path);
    my $dir = tempdir('.martha-zip-XXXXXX', DIR => dirname($path), CLEANUP => 0);
    my $record = { dir => $dir, exe => $exe, target => $path, source_hash => $expected };
    my $candidate = $record->{candidate} = File::Spec->catfile($dir, 'candidate.zip');
    my $payload = File::Spec->catfile($dir, 'verified.exe');
    my $ok = eval {
        my $zip = Archive::Zip->new;
        $zip->addFile($exe, $filename) or die "Could not add $exe to ZIP.\n";
        die "Could not write staged ZIP.\n" unless $zip->writeToFileNamed($candidate) == Archive::Zip::AZ_OK();
        my $check = Archive::Zip->new;
        die "Cannot read staged ZIP.\n" unless $check->read($candidate) == Archive::Zip::AZ_OK();
        my @names = $check->memberNames;
        die "ZIP contains unexpected members.\n" unless @names == 1 && $names[0] eq $filename;
        die "Could not extract staged ZIP for verification.\n" unless $check->extractMember($filename,$payload) == Archive::Zip::AZ_OK();
        die "ZIP payload or source changed.\n" unless $fp->($payload) eq $expected && $fp->($exe) eq $expected;
        $record->{hash} = $fp->($candidate);
        1;
    };
    my $error = $@;
    unless ($ok) { discard($record); die $error; }
    return $record;
}
sub publish {
    my ($record, $validate) = @_;
    my $fp = \&App::Martha::FileOps::fingerprint;
    my $ok = eval {
        die "ZIP candidate changed.\n" unless $fp->($record->{candidate}) eq $record->{hash};
        die "Project or EXE changed before ZIP publication. Rebuild or retry.\n"
            unless $validate->() && $fp->($record->{exe}) eq $record->{source_hash};
        App::Martha::FileOps::promote($record->{candidate}, $record->{target}, '');
        1;
    };
    my $error = $@;
    discard($record);
    die $error unless $ok;
    return $record->{target};
}
1;

