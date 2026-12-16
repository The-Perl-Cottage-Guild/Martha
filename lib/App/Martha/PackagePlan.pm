package App::Martha::PackagePlan;
use strict;
use warnings;
sub next_step {
    my ($op, $state) = @_;
    return 'stop' if !$op || $state->{failed} || $state->{cancelled}
        || ($op->{mode} // '') ne ($state->{mode} // '')
        || ($op->{environment} // '') ne ($state->{environment} // '')
        || ($op->{source} // '') ne ($state->{source} // '')
        || ($op->{configuration} // '') ne ($state->{configuration} // '')
        || ($op->{endpoint} eq 'installer' && ($op->{installer_form} // '') ne ($state->{installer_form} // ''));
    return 'build' unless $state->{build} && (!$op->{force} || $op->{built_this_operation});
    return 'run' if $op->{endpoint} eq 'run';
    return 'done' if $op->{endpoint} eq 'exe';
    return $state->{installer} && !$op->{force} ? 'done' : 'installer' if $op->{endpoint} eq 'installer';
    return 'stop';
}
# Machine-readable outcome is independent of the text displayed in Output.
sub result {
    my ($op, $completed) = @_;
    return {
        id => $op->{id}, endpoint => $op->{endpoint},
        forced => $op->{force} ? 1 : 0,
        completed => $completed ? 1 : 0,
    };
}
sub completed_for {
    my ($result, $endpoint, $force) = @_;
    return ref($result) eq 'HASH' && length($result->{id} // '')
        && ($result->{endpoint} // '') eq $endpoint && $result->{completed}
        && (!$force || $result->{forced});
}
1;
