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

my $op_result = { id=>'fixture-operation', endpoint=>'installer', force=>1 };
my $success = App::Martha::PackagePlan::result($op_result,1);
ok(App::Martha::PackagePlan::completed_for($success,'installer',1),'forced success matches requested endpoint');
ok(!App::Martha::PackagePlan::completed_for($success,'exe',1),'different endpoint cannot report success');
ok(!App::Martha::PackagePlan::completed_for(App::Martha::PackagePlan::result($op_result,0),'installer',1),
    'failure or cancellation cannot be confused with an older valid output');
ok(!App::Martha::PackagePlan::completed_for(App::Martha::PackagePlan::result({%$op_result,force=>0},1),'installer',1),
    'incremental success cannot stand in for forced completion');
ok(!App::Martha::PackagePlan::completed_for(undef,'installer',0),'missing operation is never success');
like(App::Martha::PackagePlan::stop_reason($op,{%$state,configuration=>'changed'}),qr/Build configuration changed/,'input mismatch explains stop');
like(App::Martha::PackagePlan::stop_reason($op,{%$state,cancelled=>1}),qr/Canceled by user/,'explicit cancellation explained');
done_testing;
