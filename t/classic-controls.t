use strict;
use warnings;
use Test::More;
use App::Martha::ClassicControls ();

my $nonclient = App::Martha::ClassicControls::STAP_ALLOW_NONCLIENT();
my $controls = App::Martha::ClassicControls::STAP_ALLOW_CONTROLS();
for my $flags (0 .. 7) {
    my $desired = App::Martha::ClassicControls::desired_flags($flags);
    ok($desired & $nonclient, "non-client rendering allowed from flag set $flags");
    ok(!($desired & $controls), "client visual styles disabled from flag set $flags");
    is($desired & 4, $flags & 4, "web-content setting unchanged from flag set $flags");
}
done_testing;
