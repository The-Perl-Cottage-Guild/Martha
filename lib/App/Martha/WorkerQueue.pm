package App::Martha::WorkerQueue;
use strict;
use warnings;
sub new { bless { queue => $_[1], attempt => $_[2] }, $_[0] }
# A late or duplicated completion cannot modify a newer operation.
sub accept {
    my ($event, $active) = @_;
    return (0) unless ref($event) eq 'HASH' && defined($active)
        && defined($event->{attempt}) && $event->{attempt} eq $active;
    my $payload = $event->{payload};
    my $terminal = ref($payload) eq 'HASH' && ($payload->{type} // '') =~ /(?:^DONE$|_DONE$)/;
    return (1, $payload, $terminal ? undef : $active);
}
sub defer_completion { $_[0]{terminal_type} = $_[1] }
sub enqueue {
    my ($self, @items) = @_;
    for my $item (@items) {
        if (ref($item) eq 'HASH' && ($self->{terminal_type} // '') eq ($item->{type} // '') && $self->{terminal_type}) {
            $self->{terminal} = $item;
        } else {
            $self->{queue}->enqueue({ attempt => $self->{attempt}, payload => $item });
        }
    }
}
sub finish {
    my ($self, $type) = @_;
    my $item = delete($self->{terminal}) // {type=>$type, exit_code=>1, error=>'Worker returned without a completion event'};
    $self->{queue}->enqueue({attempt=>$self->{attempt}, payload=>$item});
}
1;
