use strict;
use warnings;
use Test::More;
use JSON::PP qw(encode_json decode_json);
use App::Martha::Provenance ();

my $imports = App::Martha::Provenance::parse_objdump_imports(<<'DUMP');
C:\Perls\with spaces\NetCDF.xs.dll:     file format pei-x86-64
        DLL Name: libnetcdf-19__.dll
C:/Perls/bin/libnetcdf-19__.dll:     file format pei-x86-64
        DLL Name: LIBHDF5-0__.DLL
C:/Perls/bin/libhdf5-0__.dll:     file format pei-x86-64
        DLL Name: KERNEL32.dll
DUMP
is_deeply([App::Martha::Provenance::imported_by($imports, 'C:/Perls/bin/libhdf5-0__.dll')],
    ['C:/Perls/bin/libnetcdf-19__.dll'], 'PE import evidence identifies an immediate parent');
is_deeply([App::Martha::Provenance::imported_by($imports, 'C:/Perls/bin/libnetcdf-19__.dll')],
    ['C:/Perls/with spaces/NetCDF.xs.dll'], 'an import-table path can contain spaces');
is_deeply([App::Martha::Provenance::imported_by($imports, 'C:/Perls/bin/unknown.dll')],
    [], 'an absent import has no inferred parent');

my $saved = { dll => { time => '2026-12-15T00:00:00Z', perl => 'C:/Perls/perl.exe', entries => [{
    name => 'libhdf5-0__.dll', path => 'C:/Perls/bin/libhdf5-0__.dll', evidence => [{
        method => 'PE import table (objdump)', required_by => 'C:/Perls/bin/libnetcdf-19__.dll',
    }],
}] } };
my $report = App::Martha::Provenance::read_saved(decode_json(encode_json($saved)));
is_deeply($report, $saved, 'saved evidence retains the path, method and parent');
like(App::Martha::Provenance::describe($report->{dll}), qr/objdump\): C:\/Perls\/bin\/libnetcdf/,
    'the human-readable report includes the method and parent');
is_deeply(App::Martha::Provenance::read_saved({ perl => { entries => 'old format' } }), {},
    'projects without usable provenance can still be opened');

done_testing();
