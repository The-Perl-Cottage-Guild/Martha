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
1;
