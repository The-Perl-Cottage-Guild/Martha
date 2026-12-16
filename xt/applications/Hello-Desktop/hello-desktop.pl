#!/usr/bin/env perl
# Hello Desktop - compare working hours and prepare a meeting invitation.
use strict;
use warnings;
use utf8;
use Time::Local qw(timegm_modern);
use POSIX qw(strftime);
our $VERSION = '1.0.0';

sub parse_utc {
    my ($date, $clock) = @_;
    die "Use a date like 2026-12-17 and a 24-hour time like 15:30.\n"
        unless "$date $clock" =~ /\A(20[0-9]{2})-(\d\d)-(\d\d) ([01]\d|2[0-3]):([0-5]\d)\z/a;
    my $stamp = eval { timegm_modern(0,$5,$4,$3,$2-1,$1) };
    die "Choose an existing date between 2000 and 2099.\n" if !defined($stamp);
    return $stamp;
}
sub offset_minutes {
    my ($zone) = @_;
    die "Enter a fixed UTC offset like -06:00 or +05:30.\n"
        unless $zone =~ /\A([+-])(\d\d):([0-5]\d)\z/a;
    my $mins = ($2*60 + $3) * ($1 eq '-' ? -1 : 1);
    die "Offsets must be between -12:00 and +14:00.\n" unless $mins>=-720 && $mins<=840;
    return $mins;
}
sub local_slot {
    my ($utc,$mins,$zone) = @_;
    my $from = $utc + 60 * offset_minutes($zone);
    my $until = $from + $mins*60;
    my ($min,$hr,$weekday) = (gmtime($from))[1,2,6];
    my $time = 60*$hr + $min;
    my $greeting = $hr < 5 ? 'Hello' : $hr<12 ? 'Good morning' : $hr<18 ? 'Good afternoon' : 'Good evening';
    my $status = !$weekday || $weekday==6 ? 'Weekend' : $time<540 || $time+$mins>1020 ? 'Outside hours' : 'In hours';
    my $fmt = $until >= $from + (1440-$time)*60 ? '%a %d %b %H:%M' : '%H:%M';
    return (strftime('%a %d %b %Y %H:%M',gmtime $from),strftime($fmt,gmtime $until),$status,$greeting);
}
sub overlap {
    my ($start,$mins,@zones) = @_;
    for (my $slot = $start; $slot <= $start + 7*86400; $slot += 900) {
        return $slot unless grep { (local_slot($slot,$mins,$_))[2] ne 'In hours' } @zones;
    }
    return undef;
}
sub meeting {
    my ($title,$start,$mins,$people) = @_;
    die "Enter a meeting title.\n" if $title !~ /\S/;
    my @rows;
    for my $row (@$people) {
        my ($name,$zone) = @$row;
        next if $name !~ /\S/;
        my ($from,$to,$state,$hello) = local_slot($start,$mins,$zone);
        push @rows,[$name,$zone,$from,$to,$state,$hello];
    }
    die "Enter at least one participant.\n" unless @rows;
    my $invitation = "$title ($mins minutes)\n".strftime('%Y-%m-%d %H:%M UTC',gmtime $start)."\n\n";
    $invitation .= join "\n",map { "$_->[0]   $_->[2] to $_->[3]   (UTC$_->[1])" } @rows;
    return (\@rows,$invitation);
}
sub tests {
    require Test::More;
    my $t = parse_utc('2026-12-17','15:00');
    Test::More::is((local_slot($t,60,'-06:00'))[2],'In hours','morning open');
    Test::More::is((local_slot($t,60,'+01:00'))[2],'In hours','ends exactly at 17:00');
    Test::More::is((local_slot($t,61,'+01:00'))[2],'Outside hours','end beyond closing');
    Test::More::is(offset_minutes('+05:45'),345,'quarter hour zone');
    Test::More::is(overlap($t-900,60,'-06:00','+01:00'),$t,'first joint opening');
    Test::More::ok(!defined overlap($t,60,'+09:00','-06:00'),'no joint hours');
    Test::More::like((local_slot(parse_utc('2028-02-29','23:45'),30,'+00:00'))[1],qr/00:15/,'leap day rollover');
    Test::More::ok(!eval {parse_utc('2026-02-29','13:15');1},'reject invalid date');
    Test::More::ok(!eval {offset_minutes('+14:01');1},'reject impossible offset');
    Test::More::is((local_slot(parse_utc('2026-12-19','09:15'),30,'+00:00'))[2],'Weekend','weekend');
    Test::More::like((meeting('Planning',$t,45,[['Zoë','+00:00']]))[1],qr/Zoë/,'Unicode invitation');
    Test::More::done_testing();
}
if (@ARGV==1 && $ARGV[0] eq '--self-test') { tests(); exit }
my $smoke = @ARGV == 1 && $ARGV[0] eq '--smoke-test';
die "Usage: perl hello-desktop.pl [--self-test | --smoke-test]\n" if @ARGV && !$smoke;
require Wx;
require Wx::Event;
my $app = Wx::SimpleApp->new;
my $frame = Wx::Frame->new(undef,-1,'Hello Desktop - Meeting planner',[-1,-1],[914,660]);
$frame->SetMinSize([810,610]);
$frame->CreateStatusBar;
my $panel = Wx::Panel->new($frame,-1);
my $v = Wx::BoxSizer->new(Wx::wxVERTICAL());
sub label { Wx::StaticText->new($panel,-1,$_[0]) }
sub field { Wx::TextCtrl->new($panel,-1,$_[0],[-1,-1],[$_[1],-1]) }
sub row {
    my $h = Wx::BoxSizer->new(Wx::wxHORIZONTAL());
    $v->Add($h,0,Wx::wxLEFT()|Wx::wxRIGHT()|Wx::wxTOP()|Wx::wxEXPAND(),10);
    return $h;
}
sub cell { $_[0]->Add($_[1],$_[2]||0,Wx::wxRIGHT()|Wx::wxALIGN_CENTER_VERTICAL(),8) }
my $top = row();
my $title = field('Perl project meeting',250);
cell($top,label('Meeting')); cell($top,$title,1);
my $dur = Wx::Choice->new($panel,-1,[-1,-1],[-1,-1],[qw(15 30 45 60 90 120)]);
$dur->SetSelection(1);
cell($top,label('Minutes')); cell($top,$dur);
my ($date,$clock) = (field('',132),field('',84));
sub set_time {
    $date->ChangeValue(strftime('%Y-%m-%d',gmtime $_[0]));
    $clock->ChangeValue(strftime('%H:%M',gmtime $_[0]));
}
my $now = sub { set_time(int((time+899)/900)*900) };
$now->();
my $line = row();
cell($line,label('UTC date')); cell($line,$date); cell($line,label('Time')); cell($line,$clock);
my $timebtn = Wx::Button->new($panel,-1,'Next quarter hour');
my $match = Wx::Button->new($panel,-1,'Find shared hours');
cell($line,$timebtn); cell($line,$match);
cell(row(),label('Use each person’s UTC offset on that date. Hours are Monday to Friday, 09:00 to 17:00. Blank names are skipped.'));
my (@names,@offsets);
my @initial = (['Houston','-06:00'],['New York','-05:00'],['London','+00:00'],['','+01:00']);
for my $i (0..3) {
    my $h = row();
    push @names,field($initial[$i][0],180);
    push @offsets,field($initial[$i][1],82);
    cell($h,label('Participant '.($i+1))); cell($h,$names[-1],1); cell($h,label('UTC offset')); cell($h,$offsets[-1]);
}
my $list = Wx::ListCtrl->new($panel,-1,[-1,-1],[-1,155],Wx::wxLC_REPORT()|Wx::wxLC_SINGLE_SEL());
my @width = (132,77,178,125,120,135);
my $col=0;
for ('Participant','UTC','Starts','Ends','Availability','Greeting') {
    $list->InsertColumn($col,$_,Wx::wxLIST_FORMAT_LEFT(),$width[$col]); $col++;
}
$v->Add($list,1,Wx::wxALL()|Wx::wxEXPAND(),10);
my $msg = Wx::TextCtrl->new($panel,-1,'',[-1,-1],[-1,108],Wx::wxTE_MULTILINE()|Wx::wxTE_READONLY());
$v->Add($msg,1,Wx::wxLEFT()|Wx::wxRIGHT()|Wx::wxEXPAND(),10);
my $footer = row();
my $copy = Wx::Button->new($panel,-1,'Copy invitation');
my $later = Wx::Button->new($panel,-1,'+15 minutes');
my $earlier = Wx::Button->new($panel,-1,'-15 minutes');
cell($footer,$earlier); cell($footer,$later); $footer->AddStretchSpacer(1); cell($footer,$copy);
$v->AddSpacer(10);
$panel->SetSizer($v);
sub update {
    my ($action) = @_;
    $list->DeleteAllItems; $msg->ChangeValue(''); $copy->Disable;
    my $info = eval {
        my $utc = parse_utc($date->GetValue,$clock->GetValue);
        my $mins = 0+$dur->GetStringSelection;
        my @people = map { [$names[$_]->GetValue,$offsets[$_]->GetValue] } 0..3;
        my ($rows,$text) = meeting($title->GetValue,$utc,$mins,\@people);
        my $note='';
        if ($action) {
            my $next = $action eq 'match' ? overlap($utc,$mins,map {$_->[1]} @$rows) : $utc+$action*60;
            if (defined $next) {
                my $year=(gmtime $next)[5]+1900;
                die "Time outside 2000 to 2099.\n" if $year<2000 || $year>2099;
                set_time($next);
                ($rows,$text)=meeting($title->GetValue,$next,$mins,\@people);
            } else { $note = 'No shared slot within seven days. Try a shorter meeting or change participants.' }
        }
        for my $r (@$rows) {
            my $i = $list->InsertStringItem($list->GetItemCount,$r->[0]);
            $list->SetItem($i,$_,$r->[$_]) for 1..5;
        }
        $msg->ChangeValue($text); $copy->Enable(1);
        my $ok = grep {$_->[4] eq 'In hours'} @$rows;
        $note || "$ok of ".scalar(@$rows)." within working hours. Fixed offsets do not adjust for daylight saving.";
    };
    my $error=$@;
    if ($error) { chomp $error; $info=$error }
    $frame->SetStatusText($info);
}
sub copy_invite {
    return unless $copy->IsEnabled;
    my $clip=Wx::wxTheClipboard();
    return $frame->SetStatusText('Clipboard is busy. Try again.') unless $clip->Open;
    my $ok = $clip->SetData(Wx::TextDataObject->new($msg->GetValue));
    $clip->Flush if $ok;
    $clip->Close;
    $frame->SetStatusText($ok?'Invitation copied.':'Copy failed. Select the invitation and press Ctrl+C.');
}
Wx::Event::EVT_TEXT($panel,$_->GetId,sub {update()}) for ($date,$clock,$title,@names,@offsets);
Wx::Event::EVT_CHOICE($panel,$dur->GetId,sub {update()});
Wx::Event::EVT_BUTTON($panel,$copy->GetId,sub {copy_invite()});
Wx::Event::EVT_BUTTON($panel,$timebtn->GetId,sub {$now->();update()});
Wx::Event::EVT_BUTTON($panel,$match->GetId,sub {update('match')});
Wx::Event::EVT_BUTTON($panel,$earlier->GetId,sub {update(-15)});
Wx::Event::EVT_BUTTON($panel,$later->GetId,sub {update(15)});
my $bar = Wx::MenuBar->new;
my $menu=Wx::Menu->new;
$menu->Append(1201,"Copy &invitation\tCtrl+I"); $menu->Append(1202,"Find &shared hours\tCtrl+F");
$menu->AppendSeparator; $menu->Append(1203,"E&xit\tCtrl+Q"); $bar->Append($menu,'&Meeting');
my $help=Wx::Menu->new; $help->Append(1204,'&About Hello Desktop'); $bar->Append($help,'&Help');
$frame->SetMenuBar($bar);
Wx::Event::EVT_MENU($frame,1201,sub{copy_invite()});
Wx::Event::EVT_MENU($frame,1202,sub{update('match')});
Wx::Event::EVT_MENU($frame,1203,sub{$frame->Close});
Wx::Event::EVT_MENU($frame,1204,sub{ Wx::MessageBox("Hello Desktop $VERSION\nCompare fixed UTC offsets and copy an invitation.\nEnter the correct seasonal offsets for each date.",'About',Wx::wxOK(),$frame) });
update(); $frame->Centre; $frame->Show(1);
my ($timer,$passed);
if ($smoke) {
    $timer=Wx::Timer->new($frame,1210);
    Wx::Event::EVT_TIMER($frame,1210,sub{
        set_time(parse_utc('2026-12-17','14:30')); update('match');
        $passed=($clock->GetValue eq '15:00' && $list->GetItemCount==3 && $msg->GetValue =~ /Houston/);
        $frame->Destroy;
    });
    $timer->Start(350,1);
}
$app->MainLoop;
die "Shared time search failed.\n" if $smoke && !$passed;
print "Hello Desktop GUI check passed\n" if $smoke;
