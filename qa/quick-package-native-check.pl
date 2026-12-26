# Actual Windows Quick Package with only user decisions simulated.
use strict;
use warnings;
use Test::More;
use Wx;
use Cwd qw(abs_path);
use File::Temp qw(tempdir);
use File::Spec;
use FindBin;
use Archive::Zip ();
use App::Martha::FileOps ();
my $installed=shift or die "Martha script required";
plan skip_all=>'requires actual Windows packaging tools' unless $^O eq 'MSWin32';
open my $fh,'<',$installed or die $!;
my $gui=do {local $/;<$fh>};
$gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/ or die 'entry point';
eval $gui or die $@;
my $app=MyApp->new;
my $frame=$app->GetTopWindow;
my $base=tempdir('Martha Quick XXXXXXXX',TMPDIR=>1,CLEANUP=>1);
my $entry;
my @completed;
no warnings qw(redefine once);
local *MyFrame::_default_projects_folder=sub {$base};
local *MyFrame::_message_box=sub {
    my ($message,$title,$style)=@_;
    # The test explicitly approves overwriting its own generated recipe.
    return Wx::wxYES() if $title =~ /^Review (?:Makefile|Installer).*Changes/;
    die "Unexpected dialog $title: $message\n";
};
local *Wx::Dialog::ShowModal=sub {
    my ($dlg)=@_;
    die 'Unexpected modal: '.$dlg->GetTitle unless $dlg->GetTitle eq 'Quick Package';
    my @fields=grep { $_->isa('Wx::TextCtrl') } $dlg->GetChildren;
    $fields[0]->SetValue($entry);
    return Wx::wxID_OK();
};
local *MyFrame::_quick_package_choice=sub {
    my ($self,$title,$message,$labels,$zip,$severity)=@_;
    if (defined $zip) { return (1,1) }
    push @completed,[$title,$message,$severity];
    return ($#$labels,0);
};
for my $fixture (['Field-Notes','field-notes'],['Artwork-Proof','artwork-proof']) {
    my ($dir,$name)=@$fixture;
    $entry=abs_path(File::Spec->catfile($FindBin::Bin,'..','xt','applications',$dir,"$name.pl"));
    $frame->_reset_project;
    $frame->_refresh_packaging_dashboard;
    $frame->_quick_package_start;
    my $until=time+900;
    while ($frame->{_quick_package} && time<$until) {
        $app->Yield;
        $frame->_drain_worker_queue;
        $frame->_quick_package_tick;
        select undef,undef,undef,.1;
    }
    if ($frame->{_quick_package} || $frame->{txt_cmd_io}->GetValue !~ /\[quick\] Packaging complete\./) {
        diag $frame->{txt_cmd_io}->GetValue;
        BAIL_OUT("$name did not finish Quick Package");
    }
    my $state=$frame->_packaging_snapshot(1);
    ok($state->{build}[0] && $state->{compiled} && $state->{zipped},"$name verified EXE, installer and ZIP");
    ok(-f $frame->{_makefile_saved_path} && -f $frame->{_iss_saved_path},'automatically saved recipes');
    my $zip=Archive::Zip->new;
    is($zip->read($frame->{_zip_path}),Archive::Zip::AZ_OK(),'portable ZIP readable');
    my $file=File::Spec->catfile($base,"$name-zip.exe");
    is($zip->extractMember("$name.exe",$file),Archive::Zip::AZ_OK(),'portable EXE extracted');
    is(App::Martha::FileOps::fingerprint($file),App::Martha::FileOps::fingerprint($frame->_built_exe_path),'ZIP EXE matches verified build');
    require Win32::Process;
    my $command=qq{"$file" --smoke-test};
    {
        local $ENV{PATH}="$ENV{SystemRoot}\\System32;$ENV{SystemRoot}";
        local @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
        delete @ENV{qw(PERL5LIB PERLLIB PERL5OPT PERL_LOCAL_LIB_ROOT)};
        Win32::Process::Create(my $process,$file,$command,0,Win32::Process::NORMAL_PRIORITY_CLASS(),$base) or die "Launch failed: $^E";
        unless ($process->Wait(90000)) { $process->Kill(1); BAIL_OUT('Portable EXE timed out') }
        $process->GetExitCode(my $exit);
        is($exit,0,"$name independently launched from ZIP");
    }
}
$frame->Destroy;
done_testing;
