use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use App::Martha::InputKeys;
my $dir=tempdir(CLEANUP=>1);
my $file="$dir/data";
sub put {open my $fh,'>:raw',$file or die $!; print {$fh} $_[0];close $fh}
put('aaa');
my %cache;
my $first=App::Martha::InputKeys::display_hash(\%cache,$file);
is($first,App::Martha::InputKeys::file_hash($file),'display and exact hash initially match');
is(App::Martha::InputKeys::display_hash(\%cache,$file),$first,'cached unchanged bytes');
my @st=stat $file;
put('bbb');utime $st[8],$st[9],$file;
isnt(App::Martha::InputKeys::file_hash($file),$first,'same size/mtime exact verification independent of cache');
put('larger');
isnt(App::Martha::InputKeys::display_hash(\%cache,$file),$first,'metadata change invalidates hint');
done_testing;
