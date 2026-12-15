package App::Martha::Provenance;

use strict;
use warnings;
use File::Basename qw(basename);

sub imported_by {
    my ($imports, $path) = @_;
    my $name = lc basename($path);
    return sort grep { grep { lc($_) eq $name } @{$imports->{$_}} } keys %$imports;
}

sub parse_objdump_imports {
    my ($output) = @_;
    my (%imports, $file);
    for my $line (split /\r?\n/, $output) {
        if ($line =~ /^(.+?):\s+file format\s+\S+/) {
            $file = $1;
            $file =~ tr{\\}{/};
            $imports{$file} //= [];
        } elsif (defined($file) && $line =~ /^\s*DLL Name:\s*(\S.*?)\s*$/i) {
            push @{$imports{$file}}, $1;
        }
    }
    return \%imports;
}

sub read_saved {
    my ($saved) = @_;
    return {} unless ref($saved) eq 'HASH';
    my %report;
    for my $kind (qw(perl dll)) {
        my $snapshot = $saved->{$kind};
        next unless ref($snapshot) eq 'HASH' && ref($snapshot->{entries}) eq 'ARRAY';
        my @entries;
        for my $row (@{$snapshot->{entries}}) {
            next unless ref($row) eq 'HASH' && defined($row->{name}) && !ref($row->{name});
            my @evidence = ref($row->{evidence}) eq 'ARRAY' ? @{$row->{evidence}} : ();
            push @entries, {
                (map { ($_ => $row->{$_}) }
                    grep { defined($row->{$_}) && !ref($row->{$_}) } qw(name path state version resolution)),
                evidence => [
                    map { my $e = $_; +{ map { ($_ => $e->{$_}) }
                        grep { defined($e->{$_}) && !ref($e->{$_}) } qw(method required_by) } }
                    grep { ref($_) eq 'HASH' } @evidence
                ],
            };
        }
        $report{$kind} = {
            (map { ($_ => $snapshot->{$_}) }
                grep { defined($snapshot->{$_}) && !ref($snapshot->{$_}) } qw(time martha mode perl environment source)),
            entries => \@entries,
        };
    }
    return \%report;
}

sub describe {
    my ($snapshot) = @_;
    return '' unless $snapshot;
    my $text = join("\n",
        grep { defined && length } @$snapshot{qw(time martha environment perl mode source)}) . "\n";
    for my $entry (@{$snapshot->{entries}}) {
        my $state = $entry->{state} ? ' (' . $entry->{state} . ')' : '';
        my $version = $entry->{version} ? ' ' . $entry->{version} : '';
        my $resolution = $entry->{resolution} ? ' [' . $entry->{resolution} . ']' : '';
        $text .= "\n$entry->{name}$version$state\n    Path: "
            . ($entry->{path} || 'Unresolved') . "$resolution\n";
        for my $evidence (@{$entry->{evidence}}) {
            my $method = $evidence->{method} || 'Unknown method';
            my $reason = $evidence->{required_by} || 'Exact parent unavailable';
            $text .= "    $method: $reason\n";
        }
    }
    return $text;
}

1;
