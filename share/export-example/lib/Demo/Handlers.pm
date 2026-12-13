package Demo::Handlers;
use strict;
use warnings;

sub on_click {
    my ($frame, $event) = @_;
    $frame->{status}->SetLabel('Clicked once');
}

1;
