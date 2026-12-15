use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use CPAN::Meta::Requirements;
use App::Martha::LocalGraph;
my $root=tempdir(CLEANUP=>1);
sub put { my($name,$body)=@_; open my $fh,'>',"$root/$name" or die $!; print {$fh} $body; close $fh; "$root/$name" }
my $entry=put('app.pl',"use Helper 2;\n");
put('Helper.pm',"our \$VERSION='1.0';\nuse Leaf;\n");
put('Leaf.pm',"use Helper;\nuse Missing::Thing;\nrequire \$dynamic;\n");
put('Unused.pm',"use Unused::Dependency;\n");
my ($modules,$local,$edges,$notes)=App::Martha::LocalGraph::collect(entry=>$entry,dirs=>[$root],scan=>sub {
    my $r=CPAN::Meta::Requirements->new;
    my $text=App::Martha::FileOps::read_bytes($_[0]);
    while ($text =~ /^use ([\w:]+)(?: ([\d.]+))?;/mg) { $r->add_minimum($1,$2//0) }
    $r;
});
ok(exists $modules->{'Missing::Thing'},'reachable missing leaf found');
ok(!exists $modules->{'Unused::Dependency'},'unused code ignored');
ok(!exists $modules->{Helper},'local insufficient version never offered as external package');
is((grep {$_->{module} eq 'Helper'} @$local)[0]{state},'Local version not verified','insufficient version blocked');
like($edges->{'Missing::Thing'}[0]{required_by},qr/Leaf[.]pm$/,'parent evidence');
like($notes->[0],qr/Dynamic require/,'dynamic require warning');
done_testing;
