package App::Martha::BuildState;
use strict;
use warnings;
use App::Martha::Profiles ();

# A stamp is only an inexpensive display hint. Consumption must supply bytes.
sub verify_build {
    my ($s, $r) = @_;
    $r ||= {};
    return (0, 'Build required', 0) unless $r->{hash};
    return (0, 'EXE missing', 0) unless $s->{present};
    return (0, 'Wrong or unknown console mode', 0)
        unless defined($s->{subsystem}) && $s->{subsystem} == $s->{expected};
    return (0, 'EXE path changed', 0) unless length($r->{exe} // '') && length($s->{path} // '')
        && App::Martha::Profiles::path_key($r->{exe}) eq App::Martha::Profiles::path_key($s->{path});
    return (0, 'EXE changed', 0) unless defined($s->{hash})
        ? $s->{hash} eq $r->{hash}
        : $r->{stamp} && $r->{stamp} eq ($s->{stamp} // '');
    # A validated old binary is independent of the current source/profile.
    return (0, 'Perl unavailable', 1) unless $s->{environment_available};
    return (0, 'Source changed', 1) unless $s->{source_present}
        && length($r->{inputs} // '') && ($s->{inputs} // '') eq $r->{inputs};
    return (0, 'Makefile changed', 1) unless length($r->{recipe} // '')
        && ($s->{recipe} // '') eq $r->{recipe};
    return (0, 'Makefile pending', 1) if $s->{pending};
    return (0, 'Settings changed', 1) unless length($r->{configuration} // '')
        && ($s->{configuration} // '') eq $r->{configuration}
        && ($s->{environment} // '') eq ($r->{environment} // '');
    return (0, 'Native inputs changed or unverified', 1) if exists($s->{native_valid}) && !$s->{native_valid};
    return (1, 'Ready to run', 1);
}

sub evaluate {
    my ($s, $action) = @_;
    my ($current, $reason, $previous) = @{$s->{build}};
    my $source = $s->{source_present};
    my $env = $s->{environment_available};
    my %available = (
        source => $source && $env, build => $source && $env,
        exe => $current || $previous || ($source && $env),
        zip => $current && (!exists($s->{zip_ready}) || $s->{zip_ready}), installer => $current && (!exists($s->{installer_ready}) || $s->{installer_ready}), install => $s->{compiled},
        package => $source,
    );
    my %valid = (source => $source && $env, build => $current, exe => $current,
        zip => $s->{zipped}, installer => $s->{compiled}, install => $s->{compiled});
    my $key = $s->{keys}{$action} // '';
    my $check = $s->{checks}{$action} // '';
    my $result = $s->{results}{$action} // '';
    my $same_attempt = length($key) && ($s->{result_keys}{$action} // '') eq $key;
    my $enabled = !$s->{busy} && $available{$action} ? 1 : 0;
    my ($state, $label) = ('waiting', $available{$action} ? 'Ready' : 'Waiting');
    if (($s->{active} // '') eq $action) {
        ($state, $label) = ('working', 'Working');
    } elsif ($same_attempt && $result eq 'Failed') {
        my $exit = ($s->{attempts}{$action} // {})->{exit};
        ($state, $label) = ('failed', defined($exit) ? "Failed (exit $exit). See Output." : 'Failed. See Output.');
    } elsif ($same_attempt && $result eq 'Needs review') {
        ($state, $label) = ('stale', 'Needs review');
    } elsif ($same_attempt && $result eq 'Launched' && $valid{$action}) {
        ($state, $label) = ('passed', 'Launched');
    } elsif ($valid{$action} && ($action eq 'build' || length($check) && $check eq $key)) {
        ($state, $label) = ('passed', $action eq 'build' || $action eq 'installer' || $action eq 'zip' ? 'Current' : 'Exited successfully');
    } elsif (!$source && !$previous) {
        ($state, $label) = ('waiting', 'Select Perl source');
    } elsif (!$env && ($action eq 'source' || $action eq 'build' || $action eq 'exe' && !$current)) {
        ($state, $label) = ('stale', 'Perl unavailable');
    } elsif ($action eq 'zip' && $current && exists($s->{zip_ready}) && !$s->{zip_ready}) {
        ($state, $label) = ('waiting', 'Review version or output folder');
    } elsif ($action eq 'installer' && $current && exists($s->{installer_ready}) && !$s->{installer_ready}) {
        ($state, $label) = ('waiting', $s->{installer_reason} || 'Review installer settings');
    } elsif (($action eq 'build' || $action eq 'exe') && !$current) {
        ($state, $label) = ($reason eq 'Build required' ? 'waiting' : 'stale', $reason);
        $label = 'Ready to build' if $action eq 'build' && $reason eq 'Build required';
    } elsif ($check || $result eq 'Complete' || $result eq 'Settings changed') {
        ($state, $label) = ('stale', !$current && $action ne 'source' ? 'Rebuild required' : 'Needs review');
    }
    return { enabled => $enabled, state => $state, label => $label, reason => $reason,
        current => $current, previous => $previous,
        next => $action eq 'exe' ? ($current ? 'run' : $previous ? 'choose' : 'build') : $action };
}

1;
