package App::Martha::Diagnostics;
use strict;
use warnings;
sub redact {
    my ($text)=@_;
    return '' unless defined $text;
    # Userinfo and query values are never necessary to diagnose source URLs.
    $text =~ s{(https?://)[^/\s"'<>]+\@}{${1}[redacted]\@}gi;
    $text =~ s{(https?://[^\s"'<>?]+\?)[^\s"'<>]*}{${1}[redacted]}gi;
    $text =~ s{\b((?:[A-Z0-9_]*(?:TOKEN|PASSWORD|SECRET|API_KEY|ACCESS_KEY|CREDENTIAL)[A-Z0-9_]*)\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;]+)}{${1}[redacted]}gi;
    return $text;
}
sub redact_tree {
    my ($v)=@_;
    return {map {$_=>redact_tree($v->{$_})} keys %$v} if ref($v) eq 'HASH';
    return [map {redact_tree($_)} @$v] if ref($v) eq 'ARRAY';
    return $v if ref($v) || !defined($v);
    return redact($v);
}
1;
