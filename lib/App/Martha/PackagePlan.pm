package App::Martha::PackagePlan;
use strict;
use warnings;
sub stop_reason {
    my ($op,$state)=@_;
    return 'No packaging operation is active.' unless $op;
    return 'Canceled by user.' if $state->{cancelled};
    return 'A packaging stage failed. See Output.' if $state->{failed};
    my %labels=(mode=>'Startup behavior',environment=>'Perl environment',source=>'Project source or resources',configuration=>'Build configuration',installer_form=>'Installer settings or artwork');
    for my $key (qw(mode environment source configuration installer_form)) {
        next if $key eq 'installer_form' && $op->{endpoint} ne 'installer';
        return "$labels{$key} changed during packaging. Retry after reviewing the settings."
            if ($op->{$key}//'') ne ($state->{$key}//'');
    }
    return '';
}
sub next_step {
    my ($op, $state) = @_;
    return 'stop' if stop_reason($op,$state);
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
