use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use File::Basename qw(basename);
use File::Spec;
use App::Martha::NativeGraph;
my $dir=tempdir(CLEANUP=>1);
for (qw(A.dll B.dll XS.dll)) {open my $fh,'>',"$dir/$_" or die $!; close $fh}
my %imports=('XS.dll'=>['A.dll'],'A.dll'=>['B.dll'],'B.dll'=>['A.dll','C.dll']);
my $r=App::Martha::NativeGraph::walk(roots=>[File::Spec->catfile($dir,"XS.dll")],dirs=>[$dir],architecture=>'x64',
 system=>sub{0},inspect=>sub{my $p=basename($_[0]);{architecture=>'x64',imports=>$imports{$p}}});
like($r->{blocked}[0],qr/B[.]dll -> C[.]dll/,'missing transitive import has parent');
is(scalar @{$r->{paths}},2,'cycle deduplicated');
my $unknown=App::Martha::NativeGraph::walk(roots=>[File::Spec->catfile($dir,"XS.dll")],dirs=>[$dir],system=>sub{0},inspect=>sub{die 'tool absent'});
like($unknown->{warnings}[0],qr/tool absent/,'incomplete coverage warning');
my $bad=App::Martha::NativeGraph::walk(roots=>[File::Spec->catfile($dir,"XS.dll")],dirs=>[$dir],architecture=>'x64',system=>sub{0},inspect=>sub{{architecture=>'x86',imports=>[]}});
like($bad->{blocked}[0],qr/Architecture mismatch/,'wrong architecture');
my $copies=File::Spec->catdir($dir,'copies'); mkdir $copies or die $!;
my $aa=File::Spec->catfile($copies,'A.dll');
open my $duplicate,'>:raw',$aa or die $!; close $duplicate;
my %arg=(roots=>[File::Spec->catfile($dir,'XS.dll')],dirs=>[$dir,$copies],architecture=>'x64',
 system=>sub{0},inspect=>sub{my $p=basename($_[0]);{architecture=>'x64',imports=>$imports{$p}}});
my $same=App::Martha::NativeGraph::walk(%arg);
is(scalar @{$same->{blocked}},1,'identical runtime libraries do not create false ambiguity');
is(scalar @{$same->{edges}[0]{aliases}},1,'alias retained as evidence');
like($same->{edges}[0]{sha256},qr/^[0-9a-f]{64}$/,'SHA-256 recorded');
my $merged=App::Martha::NativeGraph::coalesce(File::Spec->catfile($dir,'A.dll'),$aa);
is(scalar @{$merged->{paths}},1,'only one identical library enters final link list');
open $duplicate,'>:raw',$aa or die $!; print {$duplicate} "different";close $duplicate;
my $conflict=App::Martha::NativeGraph::walk(%arg);
like($conflict->{blocked}[0],qr/Ambiguous dependency/,'genuine differing copies still block');
is(scalar @{App::Martha::NativeGraph::coalesce(File::Spec->catfile($dir,'A.dll'),$aa)->{blocked}},1,'different final link entries still block');
done_testing;
