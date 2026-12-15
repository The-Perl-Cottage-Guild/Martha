use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use App::Martha::NativeGraph;
my $dir=tempdir(CLEANUP=>1);
for (qw(A.dll B.dll XS.dll)) {open my $fh,'>',"$dir/$_" or die $!; close $fh}
my %imports=('XS.dll'=>['A.dll'],'A.dll'=>['B.dll'],'B.dll'=>['A.dll','C.dll']);
my $r=App::Martha::NativeGraph::walk(roots=>["$dir/XS.dll"],dirs=>[$dir],architecture=>'x64',
 system=>sub{0},inspect=>sub{my $p=$_[0];$p=~s{.*/}{};{architecture=>'x64',imports=>$imports{$p}}});
like($r->{blocked}[0],qr/B[.]dll -> C[.]dll/,'missing transitive import has parent');
is(scalar @{$r->{paths}},2,'cycle deduplicated');
my $unknown=App::Martha::NativeGraph::walk(roots=>["$dir/XS.dll"],dirs=>[$dir],system=>sub{0},inspect=>sub{die 'tool absent'});
like($unknown->{warnings}[0],qr/tool absent/,'incomplete coverage warning');
my $bad=App::Martha::NativeGraph::walk(roots=>["$dir/XS.dll"],dirs=>[$dir],architecture=>'x64',system=>sub{0},inspect=>sub{{architecture=>'x86',imports=>[]}});
like($bad->{blocked}[0],qr/Architecture mismatch/,'wrong architecture');
done_testing;
