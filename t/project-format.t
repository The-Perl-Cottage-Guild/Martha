use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use File::Path qw(make_path);
use File::Spec;
use JSON::PP ();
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
# 5.42 may serialize native boolean values as JSON true/false. _35/_36
# could write these into a mode snapshot despite rejecting them on reopen.
my $legacy_bool = <<'JSON';
{"format":"wxperl-helper-project","version":8,"build_mode":"release",
 "review_installer_preview":true,"makefile_stale":false,
 "mode_artifacts":{"release":{"review_installer_preview":true,
 "scan_failed":false,"iss_has_compiled":true,"iss_preview":"keep me"},
 "console":{"review_installer_preview":false,"scan_failed":true,"iss_has_compiled":false}},
 "iss_fields":{"desktop_icon":false,"launch_after":true,"launch_checked":true,"kill_running":false}}
JSON
my $normalized = App::Martha::ProjectFormat::parse($legacy_bool);
is_deeply($normalized->{mode_artifacts}{release}, {
    review_installer_preview=>1,scan_failed=>0,iss_has_compiled=>1,iss_preview=>'keep me'
},'legacy JSON flags normalize without losing installer preview');
is_deeply($normalized->{mode_artifacts}{console}, {
    review_installer_preview=>0,scan_failed=>1,iss_has_compiled=>0
},'inactive mode flags normalize too');
is_deeply($normalized->{iss_fields},{desktop_icon=>0,launch_after=>1,launch_checked=>1,kill_running=>0},'installer flags normalize');
is_deeply([@$normalized{qw(review_installer_preview makefile_stale)}],[1,0],'top-level JSON flags normalize');
my $resaved = JSON::PP->new->canonical->encode($normalized);
unlike($resaved,qr/:(?:true|false)\b/,'future saves use canonical numeric flags');
is_deeply(App::Martha::ProjectFormat::parse($resaved),$normalized,'normalized project reopens');
my $empty_false = App::Martha::ProjectFormat::parse('{"format":"wxperl-helper-project","version":8,"mode_artifacts":{"release":{"review_installer_preview":""}}}');
is($empty_false->{mode_artifacts}{release}{review_installer_preview},0,'legacy empty comparison is false');
for my $bad_value ('{"review_installer_preview":{}}','{"review_installer_preview":2}',
    '{"review_installer_preview":"arbitrary"}','{"iss_saved_path":true}',
    '{"review_installer_preview":[]}') {
    my $bad = '{"format":"wxperl-helper-project","version":8,"mode_artifacts":{"release":'.$bad_value.'}}';
    my $ok = eval { App::Martha::ProjectFormat::parse($bad); 1 };
    ok(!$ok,'malformed flag or path is still rejected');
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

my $art = App::Martha::ProjectFormat::parse('{"format":"wxperl-helper-project","version":8,"branding":{"desktop_icon":"","app_icon":"custom.ico"},"iss_fields":{"desktop_icon":false}}');
is($art->{branding}{desktop_icon},'','blank desktop icon remains a path override');
is($art->{iss_fields}{desktop_icon},0,'desktop task remains independent false');
$art->{branding}{desktop_icon}=0;
is(App::Martha::ProjectFormat::validate($art)->{branding}{desktop_icon},'','repair previously written zero');
$art->{branding}{desktop_icon}='branding/custom.ico';
is(App::Martha::ProjectFormat::validate($art)->{branding}{desktop_icon},'branding/custom.ico','preserve an explicit desktop override');
$art->{branding}{desktop_icon}=JSON::PP::true;
ok(!eval { App::Martha::ProjectFormat::validate($art); 1 },'boolean is not a valid artwork path');
my $pref = App::Martha::ProjectFormat::parse('{"format":"wxperl-helper-project","version":9,"overwrite_makefile":true,"overwrite_installer":false}');
is($pref->{overwrite_makefile},1,'project Makefile preference');
is($pref->{overwrite_installer},0,'project installer preference');
eval { App::Martha::ProjectFormat::parse('{"format":"wxperl-helper-project","version":9,"overwrite_makefile":2}') };
like($@,qr/Invalid boolean/,'invalid consent rejected');

done_testing;
