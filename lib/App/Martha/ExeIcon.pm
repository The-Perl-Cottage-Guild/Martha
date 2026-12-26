package App::Martha::ExeIcon;

use strict;
use warnings;
use File::Basename qw(dirname);
use File::Copy qw(copy);
use File::Temp qw(tempdir);

# Pin the official 64-bit rcedit v2.0.0 asset. With no explicit override,
# never execute an unverified download or a different executable on PATH.
use constant RCEDIT_URL => 'https://github.com/electron/rcedit/releases/download/v2.0.0/rcedit-x64.exe';
use constant RCEDIT_SHA256 => '3e7801db1a5edbec91b49a24a094aad776cb4515488ea5a4ca2289c400eade2a';
sub bundled_editor {
    require File::Spec;
    require File::ShareDir;
    my $source = File::Spec->catfile(dirname(__FILE__), '..','..','..','share','tools','rcedit-x64.exe');
    my $share = eval { File::ShareDir::dist_dir('App-Martha') };
    my $path = -f $source ? $source : $share ? File::Spec->catfile($share,'tools','rcedit-x64.exe') : '';
    die "The bundled application icon editor is missing or failed its checksum. Reinstall Martha.\n"
        unless length($path) && verified_editor($path);
    return File::Spec->rel2abs($path);
}
sub cache_path {
    require File::Spec;
    require File::HomeDir;
    my $base = $ENV{LOCALAPPDATA} || File::HomeDir->my_home;
    return File::Spec->catfile($base, 'Martha', 'tools', 'rcedit-2.0.0', 'rcedit-x64.exe');
}
sub verified_editor {
    my ($path) = @_;
    require App::Martha::FileOps;
    return 0 unless -f $path;
    return (eval { App::Martha::FileOps::fingerprint($path) } // '') eq RCEDIT_SHA256;
}
sub download_editor {
    my ($path) = @_;
    return $path if verified_editor($path);
    require HTTP::Tiny;
    require Mozilla::CA;
    require URI;
    require Digest::SHA;
    require File::Path;
    require App::Martha::FileOps;
    my $http = HTTP::Tiny->new(timeout=>30, verify_SSL=>1, max_redirect=>0, max_size=>4*1024*1024,
        SSL_options=>{SSL_ca_file=>Mozilla::CA::SSL_ca_file()});
    my $url = RCEDIT_URL;
    my $bytes;
    for my $redirect (0..5) {
        my $response = $http->get($url);
        if ($response->{success}) { $bytes = $response->{content}; last }
        if ($redirect < 5 && $response->{status} =~ /\A(?:301|302|303|307|308)\z/) {
            my $location = $response->{headers}{location} // '';
            my $next = URI->new_abs($location,$url);
            die "Icon tool redirect was not HTTPS.\n"
                unless length($location) && lc($next->scheme // '') eq 'https' && $next->host && !defined($next->userinfo);
            $url = $next->as_string;
            next;
        }
        die "Could not download rcedit (HTTP $response->{status}). Try again or choose an existing tool in Preferences.\n";
    }
    die "Icon tool checksum verification failed; no executable was installed.\n"
        unless defined($bytes) && Digest::SHA::sha256_hex($bytes) eq RCEDIT_SHA256;
    File::Path::make_path(dirname($path));
    App::Martha::FileOps::write_bytes($path,$bytes,App::Martha::FileOps::fingerprint($path));
    die "Installed icon tool checksum verification failed.\n" unless verified_editor($path);
    return $path;
}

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

# PAR's launcher declares the icon group as the string resource WINEXE.
# rcedit v2 treats group names as integer IDs, so on this launcher it can
# add a second group without replacing the one Windows actually extracts.
# Canonicalize the sole named launcher icon in our private PE copy.
# Change only the name/ID counts and the entry name, not resource data.
sub _canonical_launcher_icon_group {
    my ($bytes) = @_;
    _pe_image_end($bytes);
    my $pe = unpack('V', substr($bytes, 60, 4));
    my ($count, $optional_size) = unpack('vx12v', substr($bytes, $pe + 6, 16));
    my $opt = $pe + 24;
    my $magic = unpack('v', substr($bytes, $opt, 2));
    my $dirs = $magic == 0x10b ? 96 : $magic == 0x20b ? 112 : 0;
    die "Unsupported PE optional header\n" unless $dirs && $optional_size >= $dirs + 24;
    my ($rva, $size) = unpack('VV', substr($bytes, $opt + $dirs + 16, 8));
    return $bytes unless $rva && $size;
    my $base;
    for my $i (0 .. $count - 1) {
        my $section = $opt + $optional_size + 40 * $i;
        my ($va, $raw_size, $raw) = unpack('VVV', substr($bytes, $section + 12, 12));
        next unless $rva >= $va && $rva - $va < $raw_size;
        die "Truncated PE resource section\n" if $size > $raw_size - ($rva - $va);
        $base = $raw + $rva - $va;
        last;
    }
    die "Invalid PE resource range\n" unless defined($base) && $size >= 16 && $base + $size <= length($bytes);
    my $entries = sub {
        my ($offset) = @_;
        die "Invalid PE resource directory\n" if $offset > $size - 16;
        my ($named,$ids) = unpack('vv', substr($bytes,$base+$offset+12,4));
        die "Truncated PE resource entries\n" if ($named+$ids)*8 > $size-$offset-16;
        return ($named,$ids);
    };
    my ($root_named,$root_ids) = $entries->(0);
    for my $i (0 .. $root_named+$root_ids-1) {
        my ($type,$child) = unpack('VV',substr($bytes,$base+16+8*$i,8));
        next unless $type == 14; # RT_GROUP_ICON
        die "Invalid PE icon group directory\n" unless $child & 0x80000000;
        my $offset = $child & 0x7fffffff;
        my ($named,$ids) = $entries->($offset);
        return $bytes unless $named;
        die "Cannot safely edit multiple named launcher icon groups\n" unless $named == 1 && !$ids;
        my $name = unpack('V',substr($bytes,$base+$offset+16,4));
        die "Invalid named PE icon group\n" unless $name & 0x80000000;
        my $name_offset = $name & 0x7fffffff;
        die "Truncated PE icon group name\n" if $name_offset > $size-2;
        my $length = unpack('v',substr($bytes,$base+$name_offset,2));
        die "Truncated PE icon group name\n" if 2*$length > $size-$name_offset-2;
        my @name = unpack('v*',substr($bytes,$base+$name_offset+2,2*$length));
        die "Unrecognized named launcher icon group\n" unless join('',map {chr} @name) eq 'WINEXE';
        substr($bytes,$base+$offset+12,4) = pack('vv',0,1);
        substr($bytes,$base+$offset+16,4) = pack('V',1);
        return $bytes;
    }
    return $bytes;
}

# PAR::Packer writes ZIP central-directory and local-header offsets from
# the start of the EXE. If the PE grows, rebase those offsets. The member
# bytes, CRCs, cache identity and relative PAR trailer are untouched.
sub _move_par_archive {
    my ($payload, $old_end, $growth) = @_;
    my $footer = length($payload) - 18;
    my $cache_marker = substr($payload, $footer, 6);
    my $zip_end = $footer - ($cache_marker eq "\0CACHE" ? 40 : 0);
    die "Unrecognized PAR footer\n"
        unless $zip_end > 22 && ($cache_marker eq "\0CACHE" || $cache_marker eq "\0CLEAN");
    my $eocd = rindex($payload, "PK\x05\x06", $zip_end - 22);
    die "Unrecognized PAR ZIP directory\n" if $eocd < 0;
    my ($disk, $directory_disk, $disk_count, $count, $directory_size, $offset, $comment_size)
        = unpack('vvvvVVv', substr($payload, $eocd + 4, 18));
    die "Unsupported PAR ZIP layout or ZIP64 archive\n"
        unless !$disk && !$directory_disk && $disk_count == $count && $count < 0xffff &&
            $eocd + 22 + $comment_size == $zip_end && $directory_size <= $eocd &&
            $offset == $old_end + $eocd - $directory_size && $offset + $growth < 0xffffffff;
    my $entry = $eocd - $directory_size;
    for (1 .. $count) {
        die "Invalid PAR ZIP entry\n" unless $entry + 46 <= $eocd &&
            substr($payload, $entry, 4) eq "PK\x01\x02";
        my ($name, $extra, $comment) = unpack('vvv', substr($payload, $entry + 28, 6));
        my $local = unpack('V', substr($payload, $entry + 42, 4));
        die "Invalid PAR ZIP local header\n"
            unless $local >= $old_end && $local - $old_end < $entry &&
                $local + $growth < 0xffffffff &&
                substr($payload, $local - $old_end, 4) eq "PK\x03\x04";
        substr($payload, $entry + 42, 4) = pack('V', $local + $growth);
        $entry += 46 + $name + $extra + $comment;
    }
    die "Inconsistent PAR ZIP directory length\n" unless $entry == $eocd;
    substr($payload, $eocd + 16, 4) = pack('V', $offset + $growth);
    return $payload;
}

sub apply {
    my ($exe, $ico, $rcedit) = @_;
    die "Select an existing .ico file\n" unless defined($ico) && $ico =~ /\.ico\z/i && -f $ico;
    die "Choose an available rcedit executable\n" unless defined($rcedit) && -f $rcedit;
    require File::Spec;
    my $cached = File::Spec->canonpath(File::Spec->rel2abs(cache_path()));
    my $actual = File::Spec->canonpath(File::Spec->rel2abs($rcedit));
    ($cached, $actual) = map { lc $_ } ($cached, $actual) if $^O eq 'MSWin32';
    die "Cached application icon tool failed its checksum. Rebuild from Martha to download a verified copy.\n"
        if $actual eq $cached && !verified_editor($rcedit);

    open my $input, '<:raw', $exe or die "Open $exe: $!\n";
    my $packed = do { local $/; <$input> };
    close $input;
    my $end = _pe_image_end($packed);
    my $payload = substr($packed, $end);
    die "Unrecognized PAR payload in $exe\n" unless $payload =~ /\nPAR\.pm\n\z/;

    # Update only the native shell. Resource editors can discard the PAR overlay.
    my $work = tempdir('martha-icon-XXXXXX', DIR => dirname($exe), CLEANUP => 1);
    my $image = "$work/loader.exe";
    open my $shell, '>:raw', $image or die "Write $image: $!\n";
    print {$shell} _canonical_launcher_icon_group(substr($packed, 0, $end)) or die "Write $image: $!\n";
    close $shell or die "Close $image: $!\n";
    system { $rcedit } $rcedit, $image, '--set-icon', $ico;
    die "rcedit could not update the application icon (status $?)\n" if $? != 0;
    my $updated_length = -s $image;
    die "Resource editor produced an empty launcher\n" unless $updated_length;
    if ($updated_length < $end) {
        $payload = ("\0" x ($end - $updated_length)) . $payload;
    } elsif ($updated_length > $end) {
        $payload = _move_par_archive($payload, $end, $updated_length - $end);
    }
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
