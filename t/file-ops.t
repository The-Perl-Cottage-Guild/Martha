use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use File::Spec;
use Digest::SHA qw(sha256_hex);
use App::Martha::FileOps ();
my $root = tempdir(CLEANUP=>1);
my $file = File::Spec->catfile($root, 'settings.wxp');
my $write = \&App::Martha::FileOps::write_bytes;
my $read = \&App::Martha::FileOps::read_bytes;
my $hash = \&App::Martha::FileOps::fingerprint;
is($hash->($file), '', 'missing distinct from empty');
is($write->($file, '', ''), sha256_hex(''), 'exclusive creation of empty file');
is($hash->($file), sha256_hex(''), 'empty fingerprint');
my $old = "MZ\x00\xff\r\n";
$write->($file, $old, $hash->($file));
is($read->($file), $old, 'binary bytes are preserved');
my $prior = $hash->($file);
my @old_stat = stat $file;
is($write->($file, $old, $prior), $prior, 'no-op succeeds');
is((stat $file)[9], $old_stat[9], 'unchanged write leaves mtime');
eval { $write->($file, 'new', '') };
like($@, qr/Destination changed/, 'exclusive creation cannot clobber');
is($read->($file), $old, 'original preserved at conflict');
$write->($file, 'external edit', $prior);
eval { $write->($file, 'unreviewed replacement', $prior) };
like($@, qr/Destination changed/, 'stale reviewer fingerprint refused');
is($read->($file), 'external edit', 'external edit preserved');
{
    no warnings 'redefine';
    local *App::Martha::FileOps::_write_candidate = sub {
        my ($fh) = @_;
        print {$fh} 'partial';
        close $fh;
    };
    eval { $write->($file, 'replacement', $hash->($file)) };
    like($@, qr/Staged bytes differ/, 'short write detected before publication');
    is($read->($file), 'external edit', 'short write leaves original intact');
}
{
    no warnings 'redefine';
    local *App::Martha::FileOps::_write_candidate = sub { die "injected disk full or close failure\n" };
    eval { $write->($file, 'replacement', $hash->($file)) };
    like($@, qr/disk full or close failure/, 'write/close failure reported');
    is($read->($file), 'external edit', 'write/close failure leaves original intact');
}
{
    my $lock = App::Martha::FileOps::_lock($file);
    eval { $write->($file, 'replacement', $hash->($file)) };
    like($@, qr/Another Martha operation/, 'competing Martha write blocked');
    is($read->($file), 'external edit', 'competing write leaves original intact');
}
{
    no warnings 'redefine';
    local *App::Martha::FileOps::_publish = sub { die "injected target locked\n" };
    eval { $write->($file, 'another edit', $hash->($file)) };
    like($@, qr/injected target locked/, 'publication fault propagated');
    is($read->($file), 'external edit', 'original survives failed replacement');
}
{
    no warnings 'redefine';
    my $real = \&App::Martha::FileOps::_publish;
    my $calls = 0;
    local *App::Martha::FileOps::_publish = sub {
        if (!$calls++) { unlink $_[1] or die $!; die "simulated interrupted replacement\n"; }
        $real->(@_);
    };
    eval { $write->($file, 'replacement', $hash->($file)) };
    like($@, qr/Previous file restored/, 'restoration after interrupted replacement');
    is($read->($file), 'external edit', 'recovery restores same bytes');
}
{
    no warnings 'redefine';
    local *App::Martha::FileOps::_publish = sub {
        unlink $_[1] if -f $_[1];
        die "simulated repeated failure\n";
    };
    eval { $write->($file, 'replacement', $hash->($file)) };
    like($@, qr/Recovery needed: inspect/, 'recovery location reported');
    my ($backup) = $@ =~ /Recovery needed: inspect (.*?) and /;
    ok($backup && -f $backup, 'recovery copy retained');
    is($read->($backup), 'external edit', 'recovery contains exact previous bytes');
}
done_testing;
