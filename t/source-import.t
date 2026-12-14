use strict;
use warnings;
use Test::More;
use File::Basename qw(dirname);
use File::Path qw(make_path);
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

for my $type (qw(zip tar.gz gz)) {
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

my $folder = File::Spec->catdir($workspace, 'Local demo.zip');
for my $item (sort keys %source) {
    my $path = File::Spec->catfile($folder, split '/', $item);
    make_path(dirname($path));
    open my $handle, '>:raw', $path or die "Cannot create $path: $!";
    print {$handle} $source{$item} or die $!;
    close $handle or die $!;
}
my $empty = File::Spec->catdir($folder, 'demo', 'empty');
mkdir $empty or die $!;
is(App::Martha::SourceImport::suggested_name($folder), 'Local demo.zip', 'folder keeps its name');
my $folder_import = App::Martha::SourceImport::stage($folder, tempdir(DIR => $workspace));
is_deeply($folder_import->{programs}, ['demo/bin/test-app'], 'folder keeps its top-level layout');
ok(!defined($folder_import->{sha256}), 'folder import has no archive checksum');
ok(-d File::Spec->catdir($folder_import->{root}, 'demo', 'empty'), 'preserves empty subfolders');
for my $item (sort keys %source) {
    my $path = File::Spec->catfile($folder_import->{root}, split '/', $item);
    open my $handle, '<:raw', $path or die "Cannot open $path: $!";
    is(do { local $/; <$handle> }, $source{$item}, "folder copies $item");
}
eval { App::Martha::SourceImport::stage($folder, tempdir(DIR => $workspace), sub { die "Canceled\n" }) };
like($@, qr/Canceled/, 'folder supports cancellation');
eval { App::Martha::SourceImport::check_folder_destination($folder, File::Spec->catdir($folder, 'demo', 'new')) };
like($@, qr/outside the source folder/, 'rejects a destination nested under the source before creating it');

for my $path ('../outside.pl', 'a/../elsewhere', '/outside', 'C:/outside', 'NUL.txt', 'a\outside', 'test:stream') {
    eval { App::Martha::SourceImport::_member_path($workspace, $path) };
    like($@, qr/Unsupported archive path/, "rejects $path");
}

is(App::Martha::SourceImport::suggested_name('https://sourceforge.net/p/kephra/svn/HEAD/tree/dev/stable/'),
    'kephra', 'SourceForge project name from its tree URL');
is(App::Martha::SourceImport::suggested_name('C:\Downloads\kephra-svn-r750-dev-stable.zip'),
    'kephra', 'stable name from a locally downloaded SourceForge snapshot');

done_testing;
