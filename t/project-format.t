use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use File::Path qw(make_path);
use File::Spec;
use App::Martha::ProjectFormat ();
use App::Martha::Profiles ();
my $base = { format=>'wxperl-helper-project', version=>8,build_mode=>'release',makefile_fields=>{dist=>'dist'},iss_fields=>{install_scope=>0} };
ok(App::Martha::ProjectFormat::validate($base),'valid schema 8');
for my $version (1..7) {
    ok(App::Martha::ProjectFormat::validate({%$base,version=>$version}),'known legacy schema '.$version);
}
for my $bad ({}, {%$base,version=>99}, {%$base,makefile_fields=>[]}, {%$base,iss_fields=>{install_scope=>9}},
    {%$base,build_modes=>{console=>{dist=>[]}}}, {%$base,custom_extension=>'unknown'},
    {%$base,always_include=>[{}]}, {%$base,mode_artifacts=>{release=>{build=>[]}}}) {
    eval { App::Martha::ProjectFormat::validate($bad) }; ok($@,'malformed or future project refused before adoption');
}
my $dir=tempdir(CLEANUP=>1);
my ($a,$b,$external)=map {File::Spec->catdir($dir,$_)} qw(A B outside);
make_path($a,$b,$external);
my $mk=File::Spec->catfile($a,'Martha.mk');
my $iss=File::Spec->catfile($a,'installer.iss');
my $old = {%$base,version=>7,source_root=>'.',build_file_root=>$a,
    makefile_saved_path=>'Martha.mk',iss_saved_path=>'installer.iss',
    always_include=>[],makefile_text=>'old recipe',iss_preview_text=>'old preview',
    build_modes=>{release=>{dist=>File::Spec->catdir($a,'dist')}, console=>{dist=>$external}},
    mode_artifacts=>{release=>{makefile_saved_path=>$mk,iss_saved_path=>$iss,generated_makefile=>'custom',
                              build=>{exe=>File::Spec->catfile($a,'dist','app.exe')}},
                     console=>{makefile_saved_path=>File::Spec->catfile($external,'external.mk'), generated_makefile=>'external custom'}}};
my $moved=App::Martha::Profiles::decode_project_paths($old,File::Spec->catfile($b,'app.wxp'));
is($moved->{mode_artifacts}{release}{makefile_saved_path},File::Spec->catfile($b,'Martha.mk'),'inactive path rebase');
is($moved->{mode_artifacts}{release}{generated_makefile},'custom','custom text retained');
ok(!$moved->{mode_artifacts}{release}{build},'old evidence invalidated');
is($moved->{mode_artifacts}{console}{makefile_saved_path},'','external write destination cleared');
is($moved->{build_modes}{console}{dist},'dist-console','external output selects mode-safe default');
is($old->{mode_artifacts}{release}{makefile_saved_path},$mk,'decoder does not mutate original');
my $unanchored = {%$old}; delete $unanchored->{build_file_root};
my $unknown = App::Martha::Profiles::decode_project_paths($unanchored,File::Spec->catfile($b,'app.wxp'));
is($unknown->{mode_artifacts}{release}{makefile_saved_path},'','unanchored absolute nested path is not trusted');
my $history = {%$base, mode_artifacts=>{release=>{
    results=>{exe=>'Failed'}, result_keys=>{exe=>'same-key'}, checks=>{exe=>'same-key'},
    attempts=>{exe=>{key=>'same-key',time=>123,finished=>124,exit=>255,result=>'Failed',reason=>'EXE failed'}},
    build=>{hash=>'hash',exe=>'app.exe',time=>100}, zip_hash=>'zip',zip_input_key=>'key',
}}};
my $roundtrip = App::Martha::ProjectFormat::parse(JSON::PP->new->encode($history));
is_deeply($roundtrip, $history, 'separate previous success and failed attempt round-trip');
my $relocated = App::Martha::Profiles::decode_project_paths(
    {%$history, source_root=>'.',build_file_root=>$a},File::Spec->catfile($b,'app.wxp'));
ok(!exists $relocated->{mode_artifacts}{release}{attempts},'relocation removes local attempt evidence');
ok(!exists $relocated->{mode_artifacts}{release}{result_keys},'relocation removes local result identities');
done_testing;
