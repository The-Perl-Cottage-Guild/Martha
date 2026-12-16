use strict;
use warnings;
use Test::More;
use App::Martha::PackagePlan;
my $op={endpoint=>'installer',mode=>'release',environment=>'a',source=>'source'};
my $state={mode=>'release',environment=>'a',source=>'source',build=>0,installer=>0};
sub next_step { App::Martha::PackagePlan::next_step($op,{%$state,@_}) }
is(next_step(),'build','configure/build first');
is(next_step(build=>1),'installer','reuse verified EXE');
is(next_step(build=>1,installer=>1),'done','reuse current installer');
is(next_step(build=>1,failed=>1),'stop','failure halts');
is(next_step(cancelled=>1),'stop','cancel halts');
is(next_step(mode=>'console'),'stop','mode changed');
is(next_step(environment=>'b'),'stop','profile changed');
is(next_step(source=>'other'),'stop','source changed');
is(next_step(configuration=>'other'),'stop','build settings changed');
is(next_step(installer_form=>'other'),'stop','branding changed while packaging');
$op->{endpoint}='exe';
is(next_step(build=>1),'done','EXE-only never launches');
$op->{endpoint}='run';
is(next_step(build=>1),'run','only deliberate build and run launches');
$op->{endpoint}='installer';
$op->{force}=1;
is(next_step(build=>1,installer=>1),'build','full rebuild never reuses an old EXE');
$op->{built_this_operation}=1;
is(next_step(build=>1,installer=>1),'installer','full rebuild compiles even a current setup');
is(next_step(build=>1,failed=>1),'stop','failure cannot advance forced build');

done_testing;
