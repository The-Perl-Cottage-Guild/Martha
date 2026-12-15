use strict;
use warnings;
use Test::More;
use App::Martha::BuildState;
my $r = {hash=>'bytes', stamp=>'stamp', exe=>'app.exe', inputs=>'src', recipe=>'mk', configuration=>'cfg', environment=>'perl'};
my $s = {hash=>'bytes', stamp=>'stamp', path=>'app.exe', present=>1, subsystem=>2, expected=>2,
    source_present=>1, environment_available=>1, inputs=>'src', recipe=>'mk', configuration=>'cfg', environment=>'perl'};
my @cases = (
    ['valid', {}, 1, 1], ['missing', {present=>0}, 0, 0],
    ['wrong mode', {expected=>3}, 0, 0], ['replacement', {hash=>'other'}, 0, 0],
    ['unknown PE', {subsystem=>undef}, 0, 0], ['other path', {path=>'another.exe'}, 0, 0],
    ['source edit', {inputs=>'edit'}, 0, 1], ['no source', {source_present=>0}, 0, 1],
    ['unavailable profile', {environment_available=>0}, 0, 1],
    ['forced modules changed', {configuration=>'new'}, 0, 1],
    ['pending recipe', {pending=>1}, 0, 1], ['manual recipe', {recipe=>'edited'}, 0, 1],
    ['timestamp only', {stamp=>'later'}, 1, 1],
);
for (@cases) {
    my ($name,$over,$current,$previous)=@$_;
    my @v=App::Martha::BuildState::verify_build({%$s,%$over},$r);
    is_deeply([@v[0,2]], [$current,$previous], $name);
}
is((App::Martha::BuildState::verify_build($s,{}))[2],0,'unknown EXE has no previous verification');
my $d={source_present=>1,environment_available=>1,build=>[1,'Ready to run',1],
    keys=>{build=>'b',exe=>'e'},checks=>{exe=>'e'},results=>{exe=>'Failed'},result_keys=>{exe=>'e'}};
is(App::Martha::BuildState::evaluate($d,'build')->{state},'passed','build remains valid');
is(App::Martha::BuildState::evaluate($d,'exe')->{state},'failed','same inputs preserve latest failure');
$d->{attempts}={exe=>{exit=>255}};
is(App::Martha::BuildState::evaluate($d,'exe')->{label},'Failed (exit 255). See Output.','show exit without replacing artifact');
$d->{checks}={}; $d->{results}={};
is(App::Martha::BuildState::evaluate($d,'exe')->{label},'Ready','valid untested EXE');
$d->{build}=[0,'Source changed',1];
is(App::Martha::BuildState::evaluate($d,'exe')->{next},'choose','prior binary is distinct action');
$d->{environment_available}=0;
ok(App::Martha::BuildState::evaluate($d,'package')->{enabled},'package allows preflight for unavailable profile');
ok(!App::Martha::BuildState::evaluate($d,'build')->{enabled},'build requires environment');
$d->{busy}=1;
ok(!App::Martha::BuildState::evaluate($d,'exe')->{enabled},'busy blocks launch');
done_testing;
