use strict;
use warnings;
use Test::More;
use App::Martha::InstallerPolicy;
is(App::Martha::InstallerPolicy::launch_flags(0,1),'','no offer');
is(App::Martha::InstallerPolicy::launch_flags(1,1),'nowait postinstall skipifsilent','checked default');
like(App::Martha::InstallerPolicy::launch_flags(1,0),qr/unchecked$/,'explicit unchecked');
for my $check (0,1) {
 my $flags=App::Martha::InstallerPolicy::launch_flags(1,$check);
 my $iss=qq{[Run]\nFilename: "{app}\\demo.exe"; Description: "Different language"; Flags: $flags\n};
 is_deeply([App::Martha::InstallerPolicy::launch_settings($iss,'demo.exe')],[1,$check],'parse actual entry independent of description');
}
like(App::Martha::InstallerPolicy::setup_result(0),qr/not tested/,'not claim launched');
like(App::Martha::InstallerPolicy::setup_result(2),qr/canceled/,'canceled');
like(App::Martha::InstallerPolicy::setup_result(5),qr/interrupted/,'interrupted');
is(App::Martha::InstallerPolicy::default_flag(undef),1,'missing legacy launch preference defaults on');
is(App::Martha::InstallerPolicy::default_flag(0),0,'explicit launch preference stays off');
is(App::Martha::InstallerPolicy::artwork_path('0'),'','legacy zero becomes inherited artwork');
for my $case (['0.005_42','0.005_43'],['2026.12.16','2026.12.17'],['beta007','beta008'],['9','10'],['preview','preview.1'],['','1']) {
    is(App::Martha::InstallerPolicy::increment_version($case->[0]),$case->[1],"increment $case->[0]");
}

done_testing;
