#!/usr/bin/env perl
use strict;
use warnings;
use FindBin;
use File::Spec;
use Test::More;
my $gui = @ARGV && $ARGV[0] eq '--gui';
die "Usage: perl xt/run-applications.pl [--gui]\n" if @ARGV && !$gui;
my $base = File::Spec->catdir($FindBin::Bin, 'applications');
for my $app (qw(Artwork-Proof Desk-Calculator Field-Notes Hello-Desktop Ledger-Book Shift-Clock Storm-Track Web-Watch)) {
    my $script=File::Spec->catfile($base,$app,lc($app).'.pl');
    is(system($^X,$script,'--self-test'),0,"$app model");
    is(system($^X,$script,'--smoke-test'),0,"$app actual desktop") if $gui;
}
done_testing;
