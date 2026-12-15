package App::Martha::InputKeys;
use strict;
use warnings;
use Digest::SHA qw(sha256_hex);
use Encode ();
use JSON::PP ();
use App::Martha::FileOps ();
sub bytes_hash {
    my ($text) = @_;
    $text //= '';
    return sha256_hex(utf8::is_utf8($text) ? Encode::encode('UTF-8',$text) : $text);
}
sub key { sha256_hex(JSON::PP->new->ascii->canonical->encode($_[0])) }
sub file_hash {
    my ($path) = @_;
    return '' unless defined($path) && length($path);
    return App::Martha::FileOps::fingerprint($path);
}
# Display-only cache. Never use this in a consumption or publication check.
sub display_hash {
    my ($cache,$path) = @_;
    return '' unless defined($path) && length($path);
    my @info=stat $path;
    return '' unless @info && -f _;
    my $stamp=join(':',@info[0,1,7,9,10]);
    return $cache->{$path}[1] if exists($cache->{$path}) && $cache->{$path}[0] eq $stamp;
    %$cache=() if keys(%$cache)>8192;
    my $hash=eval { file_hash($path) } // '';
    $cache->{$path}=[$stamp,$hash];
    return $hash;
}
# No header or semantic equality grants permission to overwrite changed bytes.
sub recipe_policy {
    my ($disk, $generated, $owned, $always) = @_;
    return 'new' unless length($disk // '');
    return 'identical' if $disk eq $generated;
    return 'overwrite' if $always && length($owned // '') && $disk eq $owned;
    return 'review';
}
# ISS has two editable representations and a last saved disk fingerprint.
sub preview_policy {
    my ($preview, $disk, $base, $saved) = @_;
    my $manual_preview = length($preview // '') && $preview ne ($base // '');
    my $manual_disk = length($disk // '') && $disk ne ($saved // '') && $disk ne ($preview // '');
    return 'conflict' if $manual_preview && $manual_disk;
    return 'disk' if $manual_disk;
    return 'preview' if $manual_preview;
    return 'managed';
}
1;
