package App::Martha::ActivityIndicator;
use strict;
use warnings;

# Exactly one lamp is active. Alternate green and amber instead of
# blinking into darkness; unknown/indeterminate states fail safe to amber.
sub lamp_index {
    my ($state, $bright) = @_;
    $state //= '';
    return 2 if $state eq 'failed';
    return 0 if $state eq 'ready' || ($state eq 'working' && $bright);
    return 1;
}
1;
