use strict;
use warnings;
use Test::More;
use App::Martha::ActivityIndicator;

for my $phase (0,1) {
    is(App::Martha::ActivityIndicator::lamp_index('ready',$phase),0,'ready is steady green');
    is(App::Martha::ActivityIndicator::lamp_index('waiting',$phase),1,'waiting is steady amber');
    is(App::Martha::ActivityIndicator::lamp_index('failed',$phase),2,'failure is steady red');
    is(App::Martha::ActivityIndicator::lamp_index('unknown',$phase),1,'unknown is amber');
    is(App::Martha::ActivityIndicator::lamp_index(undef,$phase),1,'uninitialized is amber');
}
is(App::Martha::ActivityIndicator::lamp_index('working',1),0,'progress has bright green phase');
is(App::Martha::ActivityIndicator::lamp_index('working',0),1,'progress off phase lights amber instead of black');
done_testing;
