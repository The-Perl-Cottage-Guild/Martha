use strict;
use warnings;
use Test::More;
use App::Martha;
sub read_text {
    my ($path)=@_; open my $fh,'<',$path or die "$path: $!";
    local $/; return <$fh>;
}
my $v=$App::Martha::VERSION;
my $changes=read_text('Changes');
my ($last)=$changes =~ /^([0-9]+\.[0-9]+(?:_[0-9]+)?)\s+\d{4}-/m;
is($last,$v,'latest numbered Changes version agrees with code');
my $dist=read_text('dist.ini') if -f 'dist.ini';
my $iss=read_text('packaging/windows/Martha.iss') if -f 'packaging/windows/Martha.iss';
SKIP: {
    skip 'repository metadata is deliberately excluded from CPAN distribution',3 unless defined $dist && defined $iss;
    my ($dv)=$dist =~ /^version\s*=\s*(\S+)/m;
    is($dv,$v,'dist version agrees');
    my ($iv)=$iss =~ /^#define MarthaVersion "([^"]+)"/m;
    is($iv,$v,'setup version agrees');
    my ($major,$minor,$dev)=$v =~ /^(\d+)\.(\d+)_(\d+)$/;
    my ($filev)=$iss =~ /^VersionInfoVersion=([^\r\n]+)/m;
    is($filev,join('.',0,$major,0+$minor,0+$dev),'numeric setup version agrees');
}
for my $asset(qw(share/martha-rose.ico share/roundtrip/demo.wxg share/roundtrip/DemoFrame.pm share/roundtrip/app.pl wxglade-files/martha.wxg DESIGN_PHILOSOPHY.md)) {
    ok(-s $asset,"required distribution asset $asset");
}
done_testing;
