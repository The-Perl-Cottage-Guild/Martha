#!/usr/bin/env perl
# Web Watch - a single-site availability journal. No automatic network traffic.
use strict;
use warnings;
use threads;
use Thread::Queue;
use POSIX qw(strftime);
use Time::HiRes qw(time);
use HTTP::Tiny;
use Fcntl qw(O_CREAT O_EXCL O_WRONLY);
use Encode qw(encode);
our $VERSION = '1.0.0';

sub site_url {
    my ($s) = @_;
    $s =~ s/^\s+|\s+$//g;
    die "Use one HTTPS URL without a password, query, or fragment.\n"
        unless length($s)<=2048 && $s =~ m{\Ahttps://([a-z0-9.-]+)(/[a-z0-9._~+%/-]*)?\z}i;
    my ($host,$path)=(lc $1,$2 // '/');
    my @labels=split /\./,$host,-1;
    die "Enter a full website name such as www.perl.org.\n"
        if @labels<2 || length($host)>253 || $labels[-1]!~/^[a-z]{2,63}$/
        || grep { !/\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z/ } @labels;
    die "Remove invalid percent escapes from the path.\n" if $path =~ /%(?![0-9a-f]{2})/i;
    return "https://$host$path";
}
sub classify {
    my ($status) = @_;
    return 'Connection error' if $status==599;
    return 'OK' if $status>=200 && $status<300;
    return 'Redirect' if $status>=300 && $status<400;
    return 'HEAD unsupported' if $status==405 || $status==501;
    return 'Request refused' if $status==401 || $status==403;
    return 'HTTP error';
}
sub stats {
    my ($rows) = @_;
    my ($n,$good,$ms)=(scalar @$rows,0,0);
    for (@$rows) { $good++ if $_->{result} eq 'OK'; $ms+=$_->{ms} }
    return 'No checks yet' unless $n;
    return sprintf('%d checks    |    %d OK (%.1f%%)    |    Mean time %.0f ms',$n,$good,100*$good/$n,$ms/$n);
}
sub report {
    my ($rows) = @_;
    my $text="UTC\tWebsite\tResult\tHTTP\tElapsed ms\n";
    for my $r (reverse @$rows) {
        $text.=join("\t",@$r{qw(utc site result status ms)})."\n";
    }
    return $text;
}
sub save_report {
    my ($path,$rows)=@_;
    sysopen(my $out,$path,O_EXCL|O_CREAT|O_WRONLY,0600)
        or die "Choose a new filename. Could not create $path ($!).\n";
    binmode($out,':raw');
    print $out encode('UTF-8',report($rows)) or die "Could not finish the report ($!).\n";
    close $out or die "Could not finish the report ($!).\n";
}
sub single_result {
    my ($site,$code,$detail,$ms) = @_;
    $detail //= '';
    $detail =~ s/[\r\n\t]+/ /g;
    return {site=>$site, utc=>strftime('%Y-%m-%d %H:%M:%S',gmtime), status=>$code==599?'-':$code,
        result=>classify($code),ms=>int($ms+.5),detail=>substr($detail,0,200)};
}
sub worker {
    my ($in,$out) = @_;
    my @demo=( [200,'OK',132], [301,'Moved permanently',89], [503,'Service unavailable',870],
        [599,'Simulated connection timeout',8000], [200,'OK',171] );
    my $i=0;
    while (defined(my $site=$in->dequeue)) {
        if ($site eq 'Offline demonstration') {
            $out->enqueue(single_result($site,@{$demo[$i++ % @demo]}));
            next;
        }
        my $start=time;
        my $response=eval {
            require IO::Socket::SSL;
            require Net::SSLeay;
            my $client=HTTP::Tiny->new(timeout=>8,verify_SSL=>1,max_redirect=>0,
                agent=>"WebWatch/$VERSION",max_size=>16384);
            $client->head(site_url($site));
        };
        my $exception=$@;
        my $code=$response ? $response->{status} : 599;
        my $note=!$response ? $exception : $code==599 ? $response->{content} : $response->{reason};
        $out->enqueue(single_result($site,$code,$note,(time-$start)*1000));
    }
}
sub tests {
    require Test::More;
    Test::More::is(site_url(' HTTPS://WWW.PERL.ORG '),'https://www.perl.org/','normalize');
    Test::More::is(site_url('https://example.org/Case'),'https://example.org/Case','path case');
    for my $bad ('http://example.org','https://me:secret@example.org/','https://example.org/?key=1',
            'https://localhost/','https://invalid..org/','https://example.org/%GZ') {
        Test::More::ok(!eval {site_url($bad);1},'reject invalid or sensitive input');
    }
    Test::More::is(classify(405),'HEAD unsupported','unsupported method');
    my ($q,$a)=(Thread::Queue->new,Thread::Queue->new);
    my $t=threads->create(\&worker,$q,$a);
    $q->enqueue(('Offline demonstration') x 5); $q->end; $t->join;
    my @rows=map { $a->dequeue_nb } 1..5;
    Test::More::is_deeply([map {$_->{result}} @rows],[qw(OK Redirect),'HTTP error','Connection error','OK'],'five simulated events');
    Test::More::like(stats(\@rows),qr/40\.0%/,'rate');
    Test::More::is(scalar(split /\n/,report(\@rows)),6,'tabular report');
    Test::More::is($rows[3]{status},'-','transport failure is not a server status');
    Test::More::done_testing();
}
if (@ARGV==1 && $ARGV[0] eq '--self-test') { tests(); exit }
my $smoke = @ARGV==1 && $ARGV[0] eq '--smoke-test';
die "Usage: perl web-watch.pl [--self-test | --smoke-test]\n" if @ARGV && !$smoke;
# Spawn before loading Wx. Only the main thread accesses graphics or widgets.
my ($jobs,$answers)=(Thread::Queue->new,Thread::Queue->new);
my $thread=threads->create(\&worker,$jobs,$answers);
require Wx;
require Wx::Event;
my $app=Wx::SimpleApp->new;
my $frame=Wx::Frame->new(undef,-1,'Web Watch - Site availability',[-1,-1],[906,555]);
$frame->SetMinSize([750,435]);
$frame->CreateStatusBar;
my $panel=Wx::Panel->new($frame,-1);
my $page=Wx::BoxSizer->new(Wx::wxVERTICAL());
sub line {
    my $s=Wx::BoxSizer->new(Wx::wxHORIZONTAL());
    $page->Add($s,0,Wx::wxTOP()|Wx::wxLEFT()|Wx::wxRIGHT()|Wx::wxEXPAND(),12);
    return $s;
}
sub cell { $_[0]->Add($_[1],$_[2]||0,Wx::wxRIGHT()|Wx::wxALIGN_CENTER_VERTICAL(),8) }
sub label { Wx::StaticText->new($panel,-1,$_[0]) }
sub button { Wx::Button->new($panel,-1,$_[0]) }
my $top=line();
my $offline=Wx::CheckBox->new($panel,-1,'Offline demo');
$offline->SetValue(1);
my $url=Wx::TextCtrl->new($panel,-1,'https://www.perl.org/');
$url->Disable;
my $check=button('Check now');
cell($top,$offline); cell($top,$url,1); cell($top,$check);
my $explain=label('Offline demo cycles through example results. No requests leave this computer.');
cell(line(),$explain);
my $buttons=line();
my $rate=Wx::Choice->new($panel,-1,[-1,-1],[-1,-1],['1 minute','5 minutes','15 minutes','1 hour']);
$rate->SetSelection(1);
my $auto=button('Start monitoring');
my $save=button('Save report...');
my $reset=button('Clear history');
cell($buttons,label('Check every')); cell($buttons,$rate); cell($buttons,$auto);
$buttons->AddStretchSpacer(1); cell($buttons,$reset); cell($buttons,$save);
my $summary=label(stats([]));
cell(line(),$summary);
my $list=Wx::ListCtrl->new($panel,-1,[-1,-1],[-1,-1],Wx::wxLC_REPORT()|Wx::wxLC_SINGLE_SEL());
my @widths=(184,278,178,65,90);
my $i=0;
for ('Time (UTC)','Website','Result','HTTP','Time (ms)') {
    $list->InsertColumn($i,$_,Wx::wxLIST_FORMAT_LEFT(),$widths[$i]); ++$i;
}
$page->Add($list,1,Wx::wxEXPAND()|Wx::wxALL(),12);
my $detail=Wx::TextCtrl->new($panel,-1,'Select a check for its details.',[-1,-1],[-1,58],Wx::wxTE_READONLY()|Wx::wxTE_MULTILINE());
$page->Add($detail,0,Wx::wxEXPAND()|Wx::wxBOTTOM()|Wx::wxLEFT()|Wx::wxRIGHT(),12);
$panel->SetSizer($page);
my (@history,$busy,$interval,$next,$dirty,$quit,$pass);
my $timer=Wx::Timer->new($frame,2010);
sub state {
    $check->Enable(!$busy && !$interval);
    $auto->SetLabel($interval ? 'Stop monitoring' : 'Start monitoring');
    $auto->Enable($interval || !$busy);
    $offline->Enable(!$busy && !$interval);
    $url->Enable(!$busy && !$interval && !$offline->GetValue);
    $rate->Enable(!$interval && !$busy);
    $reset->Enable(@history && !$busy && !$interval);
    $save->Enable(@history ? 1 : 0);
    $summary->SetLabel(stats(\@history));
    $panel->Layout;
}
sub check_now {
    return if $busy;
    my $site=$offline->GetValue ? 'Offline demonstration' : eval {site_url($url->GetValue)};
    if (!$site) { my $err=$@; chomp $err; $interval=0; $frame->SetStatusText($err); state(); return }
    $busy=1; $frame->SetStatusText('Checking '.$site.' ...'); state();
    $jobs->enqueue($site);
}
sub show_record {
    my ($r)=@_;
    return unless $r;
    $detail->ChangeValue("$r->{site}    $r->{utc} UTC\n$r->{result}    $r->{detail}");
}
sub confirm_discard {
    return 1 if !$dirty;
    return Wx::MessageBox("Discard the checks since your last export?\nChoose No to return and save a report.",
        'Web Watch',Wx::wxYES_NO()|Wx::wxNO_DEFAULT()|Wx::wxICON_QUESTION(),$frame)==Wx::wxYES();
}
Wx::Event::EVT_CHECKBOX($panel,$offline->GetId,sub{
    $explain->SetLabel($offline->GetValue ? 'Offline demo cycles through example results. No requests leave this computer.'
        : 'Checks send HTTPS HEAD requests to the entered site. Redirects are recorded without following them.');
    state();
});
Wx::Event::EVT_BUTTON($panel,$check->GetId,sub {check_now()});
Wx::Event::EVT_BUTTON($panel,$auto->GetId,sub {
    if ($interval) {
        $interval=0;
        $frame->SetStatusText($busy ? 'Stopped. Waiting for the current check.' : 'Monitoring stopped.');
        state();
    } else {
        $interval=(60,300,900,3600)[$rate->GetSelection];
        check_now();
    }
});
Wx::Event::EVT_LIST_ITEM_SELECTED($panel,$list->GetId,sub {show_record($history[$_[1]->GetIndex])});
Wx::Event::EVT_BUTTON($panel,$reset->GetId,sub {
    return unless confirm_discard();
    @history=(); $list->DeleteAllItems; $detail->ChangeValue(''); $dirty=0; state();
    $frame->SetStatusText('History cleared.');
});
Wx::Event::EVT_BUTTON($panel,$save->GetId,sub {
    my $d=Wx::FileDialog->new($frame,'Save a new report','',strftime('site-%Y%m%d-%H%M%S.tsv',localtime),
        'Tab-separated text (*.tsv)|*.tsv',Wx::wxFD_SAVE());
    my $path=$d->ShowModal==Wx::wxID_OK() ? $d->GetPath : '';
    $d->Destroy;
    return if $path eq '';
    eval {save_report($path,\@history);1} or do {Wx::MessageBox("$@",'Export',Wx::wxOK()|Wx::wxICON_ERROR(),$frame); return};
    $dirty=0; $frame->SetStatusText("Saved $path");
});
Wx::Event::EVT_CLOSE($frame,sub{
    my ($win,$event)=@_;
    if (!$quit && $event->CanVeto && !confirm_discard()) { $event->Veto; return }
    $timer->Stop; $win->Destroy;
});
my $started=time;
Wx::Event::EVT_TIMER($frame,2010,sub {
    if (my $r=$answers->dequeue_nb) {
        $busy=0; $dirty=1;
        unshift @history,$r;
        $list->InsertStringItem(0,$r->{utc});
        my $col=1; $list->SetItem(0,$col++,$r->{$_}) for qw(site result status ms);
        show_record($r); $list->EnsureVisible(0);
        $next=time+($interval||0);
        $frame->SetStatusText("$r->{result} in $r->{ms} ms");
        state();
        if ($smoke) {
            $pass=($list->GetItemCount==1 && $r->{status}==200 && $summary->GetLabel =~ /100\.0%/);
            $quit=1; $frame->Close; return;
        }
    }
    if ($smoke && time-$started>5) { $quit=1; $frame->Close; return }
    if (!$busy && $interval) {
        if (time>=$next) {check_now()}
        else {$frame->SetStatusText('Next check in '.int($next-time+1).' s. Monitoring stops when this window closes.')}
    }
});
state(); $frame->SetStatusText('Ready. Results are kept in memory until you export them.');
$frame->Centre; $frame->Show(1); $timer->Start(200);
check_now() if $smoke;
$app->MainLoop;
$jobs->end; $thread->join;
die "Offline worker or table failed.\n" if $smoke && !$pass;
print "Web Watch GUI check passed\n" if $smoke;
