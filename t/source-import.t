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
    my @progress;
    my $result = App::Martha::SourceImport::stage($archive, $staging, undef, sub { push @progress, $_[0] });
    is($progress[0], 'Checking the source archive...', "$type reports the initial archive check");
    ok(grep({ /^Extracting source files[.]{3} \d+ extracted$/ } @progress), "$type reports files extracted");
    is($progress[-1], 'Looking for Perl entry points...', "$type reports entry point detection");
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
my @progress;
my $folder_import = App::Martha::SourceImport::stage($folder, tempdir(DIR => $workspace), undef, sub { push @progress, $_[0] });
is($progress[0], 'Copying source files...', 'folder reports the copy phase');
ok(grep({ /^Copying source files[.]{3} \d+ copied$/ } @progress), 'folder reports files copied');
is($progress[-1], 'Looking for Perl entry points...', 'folder reports entry point detection');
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

# Explicit file import uses only the selected entry (including .pm and
# extensionless scripts), while folder import retains adjacent resources.
for my $name ('chosen.pl','Chosen.pm','entry') {
    my $input=File::Spec->catfile($workspace,$name);
    open my $file,'>:raw',$input or die $!;
    print {$file} 'print 42;';
    close $file;
    my $stage=App::Martha::SourceImport::stage($input,tempdir(DIR=>$workspace));
    is_deeply($stage->{programs},[$name],"$name is the exact entry");
    is(App::Martha::SourceImport::suggested_name($input),$name =~ s/[.](?:pl|pm)\z//ir,"$name suggests a project name");
    my $project=tempdir(DIR=>$workspace);
    my $owned=App::Martha::SourceImport::install_staged($stage->{root},$project);
    ok(-f File::Spec->catfile($project,$name),"$name copied into project");
    ok(-f $input,"$name original remains");
    my $repeat=App::Martha::SourceImport::stage($input,tempdir(DIR=>$workspace));
    eval { App::Martha::SourceImport::install_staged($repeat->{root},$project) };
    like($@,qr/replace an existing project item/,"$name collision is refused");
    is_deeply(App::Martha::SourceImport::rollback_installed($owned),[],"$name rolls back");
    ok(!-e File::Spec->catfile($project,$name),"$name staged copy removed");
}
my $tree=App::Martha::SourceImport::stage($folder,tempdir(DIR=>$workspace));
my $target=tempdir(DIR=>$workspace);
my $owned=App::Martha::SourceImport::install_staged($tree->{root},$target);
ok(-f File::Spec->catfile($target,'demo','share','message.txt'),'active-project folder import keeps resource layout');
is_deeply(App::Martha::SourceImport::rollback_installed($owned),[],'folder rollback removes only owned copies');
ok(!-e File::Spec->catdir($target,'demo'),'rollback leaves no partial imported directory');
my $canceled=App::Martha::SourceImport::stage($folder,tempdir(DIR=>$workspace));
my $count=0;
eval { App::Martha::SourceImport::install_staged($canceled->{root},$target,sub { die "Canceled\n" if ++$count>3 }) };
like($@,qr/Canceled/,'active-project publication supports cancellation');
ok(!-e File::Spec->catdir($target,'demo'),'canceled publication rolls back');
done_testing;
