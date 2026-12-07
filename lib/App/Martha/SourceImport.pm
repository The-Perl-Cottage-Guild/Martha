package App::Martha::SourceImport;

use strict;
use warnings;

use Archive::Tar ();
use Archive::Zip ();
use Compress::Raw::Zlib ();
use Digest::SHA ();
use File::Basename qw(dirname);
use File::Find ();
use File::Path qw(make_path);
use File::Spec;
use HTTP::Tiny ();
use IO::Socket::SSL ();
use IO::Uncompress::Gunzip ();
use Mozilla::CA ();
use URI ();

use constant MAX_ARCHIVE => 128 * 1024 * 1024;
use constant MAX_EXPANDED => 512 * 1024 * 1024;

sub _member_path {
    my ($root, $name) = @_;
    $name =~ s{\A(?:\./)+}{};
    $name =~ s{/\z}{};
    return unless length($name) && $name ne '.';
    my @parts = split m{/}, $name, -1;
    for my $part (@parts) {
        die "Unsupported archive path: $name\n"
            if !length($part) || $part =~ /[\\:"<>|?*\x00-\x1f]|[. ]\z/
            || $part =~ /\A(?:CON|PRN|AUX|NUL|COM[0-9\x{b9}\x{b2}\x{b3}]|LPT[0-9\x{b9}\x{b2}\x{b3}])(?:\.|\z)/i;
    }
    return File::Spec->catfile($root, @parts);
}

sub _extract {
    my ($archive, $root, $staging, $check) = @_;
    open my $input, '<:raw', $archive or die "Cannot read archive: $!\n";
    read($input, my $magic, 4);
    seek($input, 0, 0) or die "Cannot rewind archive: $!\n";

    my $size = 0;
    my %written;
    my $write_member = sub {
        my ($name, $directory, $bytes, $write) = @_;
        $check->();
        my $path = _member_path($root, $name);
        return if !defined($path) && $directory;
        die "Missing archive filename.\n" unless defined $path;
        if ($directory) {
            make_path($path);
            return;
        }
        die "Duplicate archive file: $name\n" if $written{lc $path}++;
        die "Expanded archive exceeds the size limit.\n" if ($size += $bytes) > MAX_EXPANDED;
        make_path(dirname($path));
        open my $output, '>:raw', $path or die "Cannot write $name: $!\n";
        $write->($output);
        close $output or die "Cannot finish writing $name: $!\n";
    };

    if ($magic =~ /\APK(?:\x03\x04|\x05\x06)/) {
        my $zip = Archive::Zip->new();
        die "Invalid ZIP archive.\n" unless $zip->readFromFileHandle($input) == Archive::Zip::AZ_OK();
        for my $member ($zip->members) {
            my $mode = $member->unixFileAttributes & 0170000;
            die "Unsupported ZIP entry: " . $member->fileName . "\n"
                if $mode && $mode != 0100000 && $mode != 0040000;
            $write_member->($member->fileName, $member->isDirectory, $member->uncompressedSize, sub {
                my ($output) = @_;
                my $error = "Corrupt ZIP entry: " . $member->fileName . "\n";
                my ($expected_size, $expected_crc) = ($member->uncompressedSize, $member->crc32);
                my ($count, $crc) = (0, 0);
                $member->desiredCompressionMethod(Archive::Zip::COMPRESSION_STORED());
                die $error unless $member->rewindData == Archive::Zip::AZ_OK();
                while (!$member->readIsDone) {
                    $check->();
                    my ($chunk, $status) = $member->readChunk(65536);
                    die $error unless $status == Archive::Zip::AZ_OK() || $status == Archive::Zip::AZ_STREAM_END();
                    die $error if ($count += length($$chunk)) > $expected_size;
                    $crc = Compress::Raw::Zlib::crc32($$chunk, $crc);
                    print {$output} $$chunk or die "Cannot write ZIP entry: $!\n";
                    last if $status == Archive::Zip::AZ_STREAM_END();
                }
                $member->endRead;
                die $error unless $count == $expected_size && $crc == $expected_crc;
            });
        }
    } elsif ($magic =~ /\A\x1f\x8b/) {
        my $tar = File::Spec->catfile($staging, 'expanded.tar');
        my $gzip = IO::Uncompress::Gunzip->new($input, Strict => 1, MultiStream => 1)
            or die "Invalid gzip archive: $IO::Uncompress::Gunzip::GunzipError\n";
        open my $output, '>:raw', $tar or die "Cannot stage tar archive: $!\n";
        my $expanded = 0;
        while (1) {
            $check->();
            my $count = $gzip->read(my $buffer, 65536);
            die "Invalid gzip archive: " . $gzip->error . "\n" if $count < 0;
            last unless $count;
            die "Expanded archive exceeds the size limit.\n" if ($expanded += $count) > MAX_EXPANDED;
            print {$output} $buffer or die "Cannot stage tar archive: $!\n";
        }
        close $output or die "Cannot finish staging tar archive: $!\n";
        local $Archive::Tar::WARN = 0;
        my $archive_reader = Archive::Tar->new();
        my $next = $archive_reader->iter($tar) or die "Invalid tar archive.\n";
        while (my $member = $next->()) {
            die "Unsupported tar entry: " . $member->full_path . "\n"
                unless $member->is_file || $member->is_dir;
            $write_member->($member->full_path, $member->is_dir, $member->size, sub {
                my ($file) = @_;
                print {$file} $member->get_content or die "Cannot write tar entry: $!\n";
            });
        }
        die "Invalid tar archive: " . $archive_reader->error . "\n" if $archive_reader->error;
    } else {
        die "Choose a ZIP or gzip-compressed tar source archive.\n";
    }
    die "The archive contains no source files.\n" unless keys %written;
}

sub stage {
    my ($source, $staging, $check) = @_;
    $check ||= sub {};
    my $archive = $source;
    if ($source =~ m{\Ahttps://}i) {
        die "Enter an HTTPS URL without embedded credentials.\n" if $source =~ m{\Ahttps://[^/]*@}i;
        $archive = File::Spec->catfile($staging, 'download');
        open my $file, '>:raw', $archive or die "Cannot stage download: $!\n";
        my $http = HTTP::Tiny->new(
            timeout => 15, verify_SSL => 1, max_redirect => 0, max_size => 65536,
            SSL_options => { SSL_ca_file => Mozilla::CA::SSL_ca_file() },
        );
        my ($url, $size) = ($source, 0);
        for my $redirect (0 .. 5) {
            $check->();
            my $response = $http->get($url, { data_callback => sub {
                $check->();
                die "Archive exceeds the download size limit.\n" if ($size += length($_[0])) > MAX_ARCHIVE;
                print {$file} $_[0] or die "Cannot save download: $!\n";
            }});
            last if $response->{success};
            if ($response->{status} =~ /\A(?:301|302|303|307|308)\z/ && $redirect < 5) {
                my $location = $response->{headers}{location} // '';
                my $next = URI->new_abs($location, $url);
                die "Archive download redirected to an unsupported URL.\n"
                    unless length($location) && lc($next->scheme // '') eq 'https'
                        && length($next->host // '') && !defined($next->userinfo);
                $url = $next->as_string;
                next;
            }
            my $detail = $response->{status} == 599 ? $response->{content} : $response->{reason};
            die "Archive download failed ($response->{status}): $detail\n";
        }
        close $file or die "Cannot finish download: $!\n";
    }
    die "Source archive does not exist.\n" unless -f $archive;
    die "Archive exceeds the size limit.\n" if -s $archive > MAX_ARCHIVE;
    open my $digest, '<:raw', $archive or die "Cannot read archive: $!\n";
    my $checksum = Digest::SHA->new(256)->addfile($digest)->hexdigest;
    close $digest;

    my $root = File::Spec->catdir($staging, 'source');
    mkdir $root or die "Cannot stage project: $!\n";
    _extract($archive, $root, $staging, $check);
    opendir my $dir, $root or die "Cannot inspect extracted project: $!\n";
    my @children = grep { $_ ne '.' && $_ ne '..' } readdir $dir;
    closedir $dir;
    if (@children == 1) {
        my $child = File::Spec->catdir($root, $children[0]);
        $root = $child if -d $child;
    }

    my @programs;
    File::Find::find({ no_chdir => 1, wanted => sub {
        $check->();
        my $path = $File::Find::name;
        return unless -f $path;
        my $relative = File::Spec->abs2rel($path, $root);
        $relative =~ tr{\\}{/};
        if ($relative =~ /\.pl\z/i || $relative =~ m{\A(?:bin|script)/[^./]+(?:\.pm)?\z}i) {
            push @programs, $relative;
        }
    }}, $root);
    return { root => $root, sha256 => $checksum, programs => [sort @programs] };
}

1;
