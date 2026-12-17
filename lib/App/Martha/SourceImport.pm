package App::Martha::SourceImport;

use strict;
use warnings;

use Archive::Tar ();
use Archive::Zip ();
use Compress::Raw::Zlib ();
use Cwd qw(abs_path);
use Digest::SHA ();
use File::Basename qw(basename dirname);
use Fcntl qw(O_WRONLY O_CREAT O_EXCL);
use HTML::Form ();
use HTTP::Cookies ();
use JSON::PP ();
use LWP::UserAgent ();
use File::Find ();
use File::Path qw(make_path);
use File::Spec;
use HTTP::Tiny ();
use IO::Socket::SSL ();
use IO::Uncompress::Gunzip ();
use Mozilla::CA ();
use Time::HiRes qw(time);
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

sub _progress_counter {
    my ($progress, $format) = @_;
    my $last = 0;
    return sub {
        my ($count) = @_;
        my $now = time;
        return if $now - $last < 0.25;
        $last = $now;
        $progress->(sprintf($format, $count));
    };
}

sub _extract {
    my ($archive, $root, $staging, $check, $progress) = @_;
    open my $input, '<:raw', $archive or die "Cannot read archive: $!\n";
    read($input, my $magic, 4);
    seek($input, 0, 0) or die "Cannot rewind archive: $!\n";

    my $size = 0;
    my %written;
    my $files = 0;
    my $show_extracted = _progress_counter($progress, 'Extracting source files... %d extracted');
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
        $show_extracted->(++$files);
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

sub sourceforge_tree {
    my ($source) = @_;
    return $source =~ m{\Ahttps://sourceforge[.]net(/p/([a-z0-9_-]+)/[a-z0-9_-]+/(?:HEAD|[0-9]+)/tree(?:/[^?#]*)?)(?:[?#].*)?\z}i
        ? ("https://sourceforge.net$1", $2) : ();
}

# Match the same source types as the GUI's entry picker.
sub is_perl_script {
    my ($path) = @_;
    return 0 unless -f $path;
    my $name = basename($path);
    return $name =~ /[.](?:pl|pm)\z/i || $name !~ /[.]/;
}

sub suggested_name {
    my ($source) = @_;
    return '' unless length $source;
    my ($tree, $project) = sourceforge_tree($source);
    return $project if $tree;
    my $folder = -d $source;
    $source =~ s{[?#].*\z}{} if $source =~ m{\Ahttps://}i;
    $source =~ tr{\\}{/};
    my $name = basename($source);
    return $name if $folder && length($name) && $name !~ m{\A(?:/|\.{1,2})\z};
    $name =~ s/\.(?:zip|tar\.gz|tgz|gz|pl|pm)\z//i;
    $name =~ s/-svn-r[0-9]+(?:-.+)?\z//i;
    $name =~ s/[^a-zA-Z0-9._-]+/-/g;
    return $name =~ /[a-zA-Z0-9]/ ? $name : 'imported-project';
}

sub check_folder_destination {
    my ($source, $destination) = @_;
    my $root = abs_path($source) // die "Cannot resolve the source folder: $source\n";
    # The projects folder may have yet to be created. Check its existing ancestor.
    while (!-d $destination) {
        my $parent = dirname($destination);
        die "Cannot resolve the projects folder: $destination\n" if $destination eq $parent;
        $destination = $parent;
    }
    my $parent = abs_path($destination) // die "Cannot resolve the projects folder: $destination\n";
    my $relative = File::Spec->abs2rel($parent, $root);
    die "Choose a projects folder outside the source folder.\n"
        unless File::Spec->file_name_is_absolute($relative) || $relative =~ m{\A\.\.(?:[/\\]|\z)};
}

sub _check_link {
    my ($path) = @_;
    die "The source folder contains a link: $path\n" if -l $path;
    if ($^O eq 'MSWin32') {
        require Win32::File;
        Win32::File::GetAttributes($path, my $attributes) or die "Cannot inspect $path: $^E\n";
        # Windows junctions and other reparse points may pass Perl's -d test.
        die "The source folder contains a linked or redirected item: $path\n" if $attributes & 0x0400;
    }
}

sub _copy_folder {
    my ($source, $root, $staging_name, $check, $copied) = @_;
    $check->();
    _check_link($source);
    opendir my $dir, $source or die "Cannot open folder $source: $!\n";
    my @entries = grep { $_ ne '.' && $_ ne '..' } readdir $dir;
    closedir $dir or die "Cannot close folder $source: $!\n";
    mkdir $root or die "Cannot create folder $root: $!\n";

    my $files = 0;
    for my $entry (@entries) {
        $check->();
        my $path = File::Spec->catfile($source, $entry);
        my $copy = File::Spec->catfile($root, $entry);
        if (-d $path) {
            # Also catch the staging folder if Windows exposes it under another path.
            die "Choose a projects folder outside the source folder.\n" if lc($entry) eq lc($staging_name);
            $files += _copy_folder($path, $copy, $staging_name, $check, $copied);
            next;
        }
        _copy_file($path, $copy, $check);
        ++$files;
        $copied->();
    }
    return $files;
}

sub _copy_file {
    my ($path,$copy,$check)=@_;
    _check_link($path);
    die "Unsupported source file: $path\n" unless -f $path;
    open my $input, '<:raw', $path or die "Cannot read $path: $!\n";
    sysopen my $output, $copy, O_WRONLY | O_CREAT | O_EXCL or die "Cannot create $copy: $!\n";
    binmode $output or die "Cannot set binary mode for $copy: $!\n";
    while (1) {
        $check->();
        my $size = read($input, my $bytes, 65536);
        die "Cannot read $path: $!\n" unless defined $size;
        last unless $size;
        print {$output} $bytes or die "Cannot write $copy: $!\n";
    }
    close $output or die "Cannot finish writing $copy: $!\n";
}

# Install a staged tree into an existing project, without merging or replacing
# any existing top-level path. Each created file is recorded for rollback.
sub install_staged {
    my ($staged,$root,$check) = @_;
    $check ||= sub {};
    require App::Martha::FileOps;
    _check_link($root);
    die "Project folder is unavailable: $root\n" unless -d $root;
    opendir my $dh,$staged or die "Cannot inspect staged source: $!\n";
    my @names=sort grep { $_ ne '.' && $_ ne '..' } readdir $dh;
    closedir $dh;
    opendir my $existing,$root or die "Cannot inspect project: $!\n";
    my %seen=map {lc($_)=>1} readdir $existing;
    closedir $existing;
    for my $name (@names) {
        my $dest=_member_path($root,$name);
        die "Source would replace an existing project item: $dest\n"
            if !$dest || -e $dest || -l $dest || $seen{lc $name}++;
    }
    my @owned;
    my $install;
    $install=sub {
        my ($src,$dest)=@_;
        $check->();
        _check_link($src);
        if (-d $src) {
            mkdir $dest or die "Cannot create $dest: $!\n";
            push @owned,[$dest,undef];
            opendir my $dir,$src or die "Cannot read $src: $!\n";
            my @children=sort grep { $_ ne '.' && $_ ne '..' } readdir $dir;
            closedir $dir;
            for my $name (@children) {
                my $target=_member_path($dest,$name) or die "Invalid source path: $name\n";
                $install->(File::Spec->catfile($src,$name),$target);
            }
        } else {
            my $hash=App::Martha::FileOps::promote($src,$dest,'');
            push @owned,[$dest,$hash];
        }
    };
    my $ok=eval {
        $install->(File::Spec->catfile($staged,$_),File::Spec->catfile($root,$_)) for @names;
        1;
    };
    undef $install;
    unless ($ok) {
        my $error=$@;
        my $retained=rollback_installed(\@owned);
        $error.="Files retained for safety:\n".join("\n",@$retained)."\n" if @$retained;
        die $error;
    }
    return \@owned;
}

sub rollback_installed {
    my ($owned)=@_;
    require App::Martha::FileOps;
    my @retained;
    for my $row (reverse @$owned) {
        my ($path,$hash)=@$row;
        if (defined $hash) {
            # Never delete a file that has been edited since we published it.
            next unless -e $path || -l $path;
            push @retained,$path unless eval { App::Martha::FileOps::fingerprint($path) eq $hash && unlink $path };
        } else {
            push @retained,$path unless rmdir $path;
        }
    }
    return \@retained;
}

sub _sourceforge_archive {
    my ($tree, $check, $progress) = @_;
    my $ua = LWP::UserAgent->new(timeout => 15, max_size => 2 * 1024 * 1024,
        cookie_jar => HTTP::Cookies->new, max_redirect => 0,
        ssl_opts => { verify_hostname => 1, SSL_ca_file => Mozilla::CA::SSL_ca_file() });
    my $get = sub {
        my ($url) = @_;
        $check->();
        my $response = $ua->get($url);
        die "SourceForge returned " . $response->status_line . ".\n" unless $response->is_success;
        return $response;
    };
    $progress->('Requesting a SourceForge snapshot...');
    my $page = $get->($tree);
    my ($form) = grep { ($_->attr('class') // '') eq 'tarball' } HTML::Form->parse($page);
    die "SourceForge did not offer a snapshot on that page.\n" unless $form;
    my ($repo) = $tree =~ m{\Ahttps://sourceforge[.]net(/p/[^/]+/[^/]+)/};
    my $origin = 'https://sourceforge.net';
    my $request = $form->make_request;
    die "SourceForge returned an unexpected snapshot form.\n"
        unless $request->method eq 'POST'
            && $request->uri->as_string =~ m{\A\Q$origin$repo\E/(?:HEAD|[0-9]+)/tarball\z};
    $request->header(Referer => $tree, Origin => $origin);
    my $response = $ua->request($request);
    if ($response->code =~ /\A30[23]\z/) {
        my $location = URI->new_abs($response->header('Location') // '', $origin);
        die "SourceForge returned an unexpected snapshot page.\n"
            unless $location->as_string =~ m{\A\Q$origin$repo\E/(?:HEAD|[0-9]+)/tarball(?:\?[^#]*)?\z};
        $response = $get->($location);
    }
    die "SourceForge did not accept the snapshot request (" . $response->status_line . ").\n"
        unless $response->is_success;
    my $job = $response->decoded_content;
    my ($status) = $job =~ m{["'](\Q$repo\E/[0-9]+/tarball_status(?:\?[^"']*)?)["']};
    my ($download) = $job =~ m{["'](https://sourceforge[.]net/code-snapshots/svn/[^"'<> ]+\.zip)["']};
    die "SourceForge did not provide a snapshot download link.\n" unless $download;
    return $download if !$status && $job =~ /<h2 class="complete">/;
    die "SourceForge did not provide a snapshot status.\n" unless $status;
    $progress->('Waiting for SourceForge to prepare the snapshot...');
    for (1 .. 30) {
        my $state = JSON::PP::decode_json($get->($origin . $status)->decoded_content)->{status};
        return $download if $state eq 'complete';
        die "SourceForge could not prepare the snapshot ($state).\n" unless $state eq 'busy' || $state eq 'pending' || $state eq 'ready';
        for (1 .. 10) { $check->(); select undef, undef, undef, 0.2; }
    }
    die "SourceForge is still preparing the snapshot. Try again or download it in your browser.\n";
}

sub stage {
    my ($source, $staging, $check, $progress) = @_;
    $check ||= sub {};
    $progress ||= sub {};
    my $root = File::Spec->catdir($staging, 'source');
    my $checksum;
    if (-d $source) {
        check_folder_destination($source, $staging);
        $progress->('Copying source files...');
        my $count = 0;
        my $show_copied = _progress_counter($progress, 'Copying source files... %d copied');
        die "The folder contains no source files.\n"
            unless _copy_folder($source, $root, basename($staging), $check, sub { $show_copied->(++$count) });
    } elsif (is_perl_script($source)) {
        $progress->('Copying selected Perl script...');
        mkdir $root or die "Cannot create folder $root: $!\n";
        my $name=basename($source);
        my $dest=_member_path($root,$name) or die "Unsupported script name: $name\n";
        _copy_file($source,$dest,$check);
        $progress->('Looking for Perl entry points...');
        return {root=>$root, programs=>[$name]};
    } else {
        ($root, $checksum) = _stage_archive($source, $staging, $root, $check, $progress);
    }

    $progress->('Looking for Perl entry points...');
    my @programs;
    File::Find::find({ no_chdir => 1, wanted => sub {
        $check->();
        my $path = $File::Find::name;
        return unless -f $path;
        my $relative = File::Spec->abs2rel($path, $root);
        $relative =~ tr{\\}{/};
        if ($relative =~ /\.pl\z/i || $relative =~ m{(?:\A|/)(?:bin|script)/[^./]+\z}i) {
            push @programs, $relative;
        }
    }}, $root);
    return { root => $root, sha256 => $checksum, programs => [sort @programs] };
}

sub _stage_archive {
    my ($source, $staging, $root, $check, $progress) = @_;
    my ($tree) = sourceforge_tree($source);
    $source = _sourceforge_archive($tree, $check, $progress) if $tree;
    my $archive = $source;
    if ($source =~ m{\Ahttps://}i) {
        $progress->('Downloading the source archive...');
        die "Enter an HTTPS URL without embedded credentials.\n" if $source =~ m{\Ahttps://[^/]*@}i;
        $archive = File::Spec->catfile($staging, 'download');
        open my $file, '>:raw', $archive or die "Cannot stage download: $!\n";
        my $http = HTTP::Tiny->new(
            timeout => 15, verify_SSL => 1, max_redirect => 0, max_size => 65536,
            SSL_options => { SSL_ca_file => Mozilla::CA::SSL_ca_file() },
        );
        my ($url, $size) = ($source, 0);
        my $show_downloaded = _progress_counter($progress, 'Downloading source archive... %.1f MiB');
        for my $redirect (0 .. 5) {
            $check->();
            my $response = $http->get($url, { data_callback => sub {
                $check->();
                die "Archive exceeds the download size limit.\n" if ($size += length($_[0])) > MAX_ARCHIVE;
                print {$file} $_[0] or die "Cannot save download: $!\n";
                $show_downloaded->($size / (1024 * 1024));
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
    $progress->('Checking the source archive...');
    $check->();
    die "Source archive does not exist.\n" unless -f $archive;
    die "Archive exceeds the size limit.\n" if -s $archive > MAX_ARCHIVE;
    open my $digest, '<:raw', $archive or die "Cannot read archive: $!\n";
    my $checksum = Digest::SHA->new(256)->addfile($digest)->hexdigest;
    close $digest;

    mkdir $root or die "Cannot stage project: $!\n";
    $progress->('Extracting source files...');
    _extract($archive, $root, $staging, $check, $progress);
    opendir my $dir, $root or die "Cannot inspect extracted project: $!\n";
    my @children = grep { $_ ne '.' && $_ ne '..' } readdir $dir;
    closedir $dir;
    if (@children == 1) {
        my $child = File::Spec->catdir($root, $children[0]);
        $root = $child if -d $child;
    }

    return ($root, $checksum);
}

1;
