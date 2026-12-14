use strict;
use warnings;
use Test::More;
use File::Path qw(make_path);
use File::Spec;
use File::Temp qw(tempdir);
use App::Martha::Resources ();

my $root = tempdir(CLEANUP => 1);
my $outside = tempdir(CLEANUP => 1);
my $folder = File::Spec->catdir($root, 'My Assets');
make_path($folder);
my $file = File::Spec->catfile($folder, 'sample.txt');
open my $handle, '>', $file or die $!;
print {$handle} "sample\n";
close $handle;

is(App::Martha::Resources::project_relative_path($root, $file), 'My Assets/sample.txt',
    'selection keeps its project-relative path');
is_deeply([App::Martha::Resources::packaging_paths($root, 'My Assets/sample.txt', 'My Assets',
        'My Assets', 'share/sample.txt')], [[$folder, 'My Assets']],
    'folders include their descendants and the implicit share folder is separate');
eval { App::Martha::Resources::project_relative_path($root, $outside) };
like($@, qr/inside the project/, 'reject a selection outside the project');
eval { App::Martha::Resources::packaging_paths($root, '../sample.txt') };
like($@, qr/Invalid project resource path/, 'reject traversal in saved settings');
eval { App::Martha::Resources::packaging_paths($root, 'My Assets/missing.txt') };
like($@, qr/Resource is missing/, 'missing resource blocks generation');
my $entry = File::Spec->catfile($root, 'app.pl');
my $share = File::Spec->catdir($root, 'share');
make_path($share);
my $automatic = File::Spec->catfile($share, 'logo.txt');
sub write_fixture {
    my ($path, $body) = @_;
    open my $out, '>:raw', $path or die $!;
    print {$out} $body or die $!;
    close $out or die $!;
}
write_fixture($entry, 'print 1;');
write_fixture($automatic, 'logo');
my $digest = sub { App::Martha::Resources::packaging_digest($root, $root, $entry, 'My Assets') };
my $initial = $digest->();
write_fixture($automatic, 'LOGO');
isnt($digest->(), $initial, 'content changes in automatic share resources affect build freshness');
my $after_share = $digest->();
write_fixture($file, "another sample\n");
isnt($digest->(), $after_share, 'content changes inside a manually included folder affect freshness');
my $after_file = $digest->();
unlink $file or die $!;
isnt($digest->(), $after_file, 'deleting a resource affects freshness');
done_testing;
