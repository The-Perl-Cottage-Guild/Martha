use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use File::Spec;
use App::Martha::Artifacts ();
use App::Martha::FileOps ();
my $root = tempdir(CLEANUP=>1);
my $target = File::Spec->catfile($root,'program.exe');
my $sentinel = File::Spec->catfile($root,'keep.zip');
my $write = \&App::Martha::FileOps::write_bytes;
my $read = \&App::Martha::FileOps::read_bytes;
sub pe {
    my ($subsystem,$name)=@_;
    my $data = "\0" x 200;
    substr($data,0,2)='MZ';
    substr($data,60,4)=pack('V',64);
    substr($data,64,4)="PE\0\0";
    substr($data,88,2)=pack('v',0x20b);
    substr($data,156,2)=pack('v',$subsystem);
    return $data.$name;
}
my $old = pe(2,'old');
$write->($target,$old,'');
$write->($sentinel,'keep','');
for my $case ('missing','wrong-subsystem','multiple','wrong-name','changed-destination','locked') {
    my $stage = App::Martha::Artifacts::stage($target);
    ok(!-e $stage->{candidate}, "$case: private candidate starts absent");
    if ($case eq 'wrong-name') {
        $write->(File::Spec->catfile($stage->{dir},'other.exe'),pe(2,'other'),'');
    } elsif ($case ne 'missing') {
        $write->($stage->{candidate},pe($case eq 'wrong-subsystem' ? 3:2,'new'),'');
    }
    $write->(File::Spec->catfile($stage->{dir},'extra.txt'),'extra','') if $case eq 'multiple';
    $write->($target, pe(2,'external')) if $case eq 'changed-destination';
    my $expected = $read->($target);
    {
        no warnings 'redefine';
        my $real = \&App::Martha::FileOps::_publish;
        local *App::Martha::FileOps::_publish = $case eq 'locked' ? sub {die "locked\n"} : $real;
        eval { App::Martha::Artifacts::publish($stage,2) };
        ok($@, "$case candidate rejected");
    }
    is($read->($target), $expected, "$case previous bytes preserved");
    is($read->($sentinel),'keep', "$case unrelated output unchanged");
}
for my $bytes (pe(2,'new'),pe(2,'new')) {
    my $stage = App::Martha::Artifacts::stage($target);
    $write->($stage->{candidate},$bytes,'');
    ok(App::Martha::Artifacts::publish($stage,2),'fresh candidate promoted, even when bytes identical');
    is($read->($target),$bytes,'published exact bytes');
    ok(!-e $stage->{dir},'only owned empty staging directory removed');
}
my $same = $read->($target);
utime(1234567890,1234567890,$target) or die $!;
my $stage = App::Martha::Artifacts::stage($target);
$write->($stage->{candidate},$same,'');
ok(App::Martha::Artifacts::publish($stage,2,1),'forced rebuild replaces identical bytes');
cmp_ok((stat($target))[9],'>',1234567890,'fresh artifact timestamp proves replacement');
is($read->($target),$same,'fresh artifact exact content');
done_testing;
