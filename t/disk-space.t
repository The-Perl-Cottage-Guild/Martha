use strict;
use warnings;
use Test::More;
use App::Martha::DiskSpace ();

is(App::Martha::DiskSpace::disk_full_message("Could not write file 'tmp.exe': No space left on device\r\n"),
    "Could not write file 'tmp.exe': No space left on device", 'preserve the useful filename from a disk error');
ok(App::Martha::DiskSpace::disk_full_message('There is not enough space on the disk.'), 'Windows disk error is recognized');
is(App::Martha::DiskSpace::disk_full_message('Unable to locate these DLLs'), undef,
    'a downstream DLL message is not itself a disk error');
done_testing();
