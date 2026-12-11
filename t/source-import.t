use strict;
use warnings;
use Test::More;
use File::Spec;
use File::Temp qw(tempdir);
use App::Martha::SourceImport ();

my $workspace = tempdir('martha import XXXXXXXX', TMPDIR => 1, CLEANUP => 1);
my %source = (
    'demo/bin/test-app' => '#!/usr/bin/perl',
    'demo/lib/App/TestApp.pm' => 'package App::TestApp; 1;',
    'demo/share/message.txt' => 'Bundled resource',
    'demo/Makefile' => 'Original Makefile',
);

for my $type (qw(zip tar.gz)) {
    my $archive = File::Spec->catfile($workspace, "demo.$type");
    if ($type eq 'zip') {
        my $zip = Archive::Zip->new();
        $zip->addString($source{$_}, $_) for sort keys %source;
        is($zip->writeToFileNamed($archive), Archive::Zip::AZ_OK(), 'created ZIP fixture');
    } else {
        my $tar = Archive::Tar->new();
        $tar->add_data($_, $source{$_}) for sort keys %source;
        ok($tar->write($archive, Archive::Tar::COMPRESS_GZIP()), 'created tar.gz fixture');
    }

    my $staging = tempdir(DIR => $workspace);
    my $result = App::Martha::SourceImport::stage($archive, $staging);
    like($result->{sha256}, qr/\A[0-9a-f]{64}\z/, "$type records checksum");
    is_deeply($result->{programs}, ['bin/test-app'], "$type discovers nested entry point");
    for my $item (sort keys %source) {
        my (undef, @parts) = split '/', $item;
        my $file = File::Spec->catfile($result->{root}, @parts);
        open my $handle, '<:raw', $file or die "Can't open $file: $!";
        is(do { local $/; <$handle> }, $source{$item}, "$type preserves @parts");
    }

    eval { App::Martha::SourceImport::stage($archive, tempdir(DIR => $workspace), sub { die "Canceled\n" }) };
    like($@, qr/Canceled/, "$type supports cancellation");
}

for my $path ('../outside.pl', 'a/../elsewhere', '/outside', 'C:/outside', 'NUL.txt', 'a\outside', 'test:stream') {
    eval { App::Martha::SourceImport::_member_path($workspace, $path) };
    like($@, qr/Unsupported archive path/, "rejects $path");
}

is(App::Martha::SourceImport::suggested_name('https://sourceforge.net/p/kephra/svn/HEAD/tree/dev/stable/'),
    'kephra', 'SourceForge project name from its tree URL');
is(App::Martha::SourceImport::suggested_name('C:\Downloads\kephra-svn-r750-dev-stable.zip'),
    'kephra', 'stable name from a locally downloaded SourceForge snapshot');

done_testing;
