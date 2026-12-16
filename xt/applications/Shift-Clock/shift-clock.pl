#!/usr/bin/env perl
# Shift Clock - a hand-written wxPerl time log. All times in the model are seconds.
use 5.016;
use strict;
use warnings;
use utf8;
use Time::HiRes ();
use POSIX qw(strftime);
use File::Basename qw(dirname);
use File::Temp qw(tempfile);
use Encode qw(encode FB_CROAK);
use JSON::PP ();

our $VERSION = '1.0.0';

# Use elapsed time for durations, local wall time only for the log's date stamps.
# A delayed GUI event must never make a worker lose minutes.
my $clock_id = eval {
    my $id = Time::HiRes::CLOCK_MONOTONIC();
    die unless defined Time::HiRes::clock_gettime($id);
    $id;
};
my ($last_tick, $wraps) = (undef, 0);
sub now {
    return Time::HiRes::clock_gettime($clock_id) if defined $clock_id;
    if ($^O eq 'MSWin32') {
        require Win32;
        my $tick = Win32::GetTickCount() % 4294967296;
        ++$wraps if defined($last_tick) && $tick < $last_tick;
        $last_tick = $tick;
        return ($tick + $wraps * 4294967296) / 1000;
    }
    return Time::HiRes::time();
}
sub local_stamp { strftime('%Y-%m-%d %H:%M:%S', localtime($_[0])) }
sub hms {
    my $s = int($_[0]);
    return sprintf '%02d:%02d:%02d', int($s / 3600), int($s / 60) % 60, $s % 60;
}
sub task_name {
    my ($name) = @_;
    die "Provide a task name.\n" if !defined($name) || ref $name;
    $name =~ s/^\s+|\s+$//g;
    die "Enter a task name before starting.\n" if $name eq '';
    die "Use a single line of up to 120 characters.\n" if length($name) > 120 || $name =~ /[[:cntrl:]]/;
    return $name;
}
sub begin_shift {
    my ($name, $goal, $tick, $stamp) = @_;
    die "Choose a goal of 0 to 1440 minutes.\n" unless defined($goal) && $goal =~ /\A[0-9]{1,4}\z/ && $goal <= 1440;
    return { task => task_name($name), goal => 60 * $goal, start => $stamp,
             work => 0, rest => 0, phase => 'work', since => $tick };
}
sub elapsed {
    my ($s, $tick) = @_;
    my $delta = $tick > $s->{since} ? $tick - $s->{since} : 0;
    return ($s->{work} + ($s->{phase} eq 'work' ? $delta : 0),
            $s->{rest} + ($s->{phase} eq 'rest' ? $delta : 0));
}
sub toggle_break {
    my ($s, $tick) = @_;
    ($s->{work}, $s->{rest}) = elapsed($s, $tick);
    $s->{since} = $tick;
    $s->{phase} = $s->{phase} eq 'work' ? 'rest' : 'work';
}
sub finish_shift {
    my ($s, $tick, $stamp) = @_;
    my ($work, $rest) = elapsed($s, $tick);
    # Retain milliseconds across repeated short pauses.
    return { task => $s->{task}, goal => $s->{goal}, start => $s->{start}, end => $stamp,
             work => 0 + sprintf('%.3f', $work), rest => 0 + sprintf('%.3f', $rest) };
}
sub totals {
    my ($rows, $task) = @_;
    my ($work, $rest) = (0, 0);
    for my $row (@$rows) {
        next if defined($task) && $task ne $row->{task};
        $work += $row->{work};
        $rest += $row->{rest};
    }
    return ($work, $rest);
}
sub quote_cell {
    my ($v) = @_;
    $v = "'$v" if $v =~ /\A\s*[=+\-@]/; # avoid spreadsheet formulas in task names
    $v =~ s/"/""/g;
    return qq{"$v"};
}
sub csv_bytes {
    my ($rows) = @_;
    my $csv = "Task,Started (local),Finished (local),Work seconds,Break seconds,Goal seconds\r\n";
    for my $r (@$rows) {
        $csv .= join(',', quote_cell($r->{task}), @$r{qw(start end work rest goal)}) . "\r\n";
    }
    return "\xef\xbb\xbf" . encode('UTF-8', $csv, FB_CROAK);
}
sub book_bytes {
    return JSON::PP->new->utf8->canonical->pretty->encode({format => 'shift-clock/1', records => $_[0]});
}
sub decode_book {
    my ($bytes) = @_;
    my $book = JSON::PP->new->utf8->max_depth(8)->decode($bytes);
    die "Please open a Shift Clock log.\n"
        unless ref($book) eq 'HASH' && ($book->{format} // '') eq 'shift-clock/1' && ref($book->{records}) eq 'ARRAY';
    my @rows;
    for my $r (@{$book->{records}}) {
        die "Invalid time record.\n" unless ref($r) eq 'HASH';
        my %record = (task => task_name($r->{task}));
        for my $key (qw(start end)) {
            die "Invalid $key time.\n" unless ($r->{$key} // '') =~ /\A[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}\z/;
            $record{$key} = $r->{$key};
        }
        for my $key (qw(work rest goal)) {
            die "Invalid $key duration.\n" unless ($r->{$key} // '') =~ /\A[0-9]{1,10}(?:\.[0-9]{1,3})?\z/;
            $record{$key} = 0 + $r->{$key};
        }
        push @rows, \%record;
    }
    return \@rows;
}
sub read_book {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "Cannot open $path ($!).\n";
    die "The log exceeds 16 MiB.\n" if -s $fh > 16 * 1024 * 1024;
    local $/;
    my $bytes = <$fh>;
    close($fh) or die "Cannot finish reading the log ($!).\n";
    return decode_book($bytes);
}
sub write_bytes {
    my ($path, $bytes) = @_;
    my ($fh, $tmp) = tempfile('shift-XXXXXXXX', DIR => dirname($path), UNLINK => 0);
    my $ok = eval {
        binmode($fh, ':raw') or die "Cannot switch to binary mode ($!).\n";
        print {$fh} $bytes or die "Cannot write the log ($!).\n";
        close($fh) or die "Cannot finish writing the log ($!).\n";
        rename($tmp, $path) or die "Cannot replace $path ($!). Try another name or close the file in other programs.\n";
        1;
    };
    if (!$ok) {
        my $error = $@;
        close $fh if defined fileno($fh);
        unlink $tmp;
        die $error;
    }
}

sub self_test {
    require Test::More;
    Test::More->import;
    my $t = '2026-01-01 08:00:00';
    my $s = begin_shift('  Café, "book"  ', 25, 100, $t);
    is($s->{task}, 'Café, "book"', 'trim task name');
    is($s->{goal}, 1500, 'goal in seconds');
    is_deeply([elapsed($s, 701)], [601, 0], 'elapsed time is independent of number of timer events');
    toggle_break($s, 701);
    is_deeply([elapsed($s, 916)], [601, 215], 'work freezes during break');
    toggle_break($s, 916);
    toggle_break($s, 916.25);
    toggle_break($s, 917);
    my $r = finish_shift($s, 918.75, '2026-01-01 08:13:39');
    is($r->{work}, 603, 'short work intervals accumulate');
    is($r->{rest}, 215.75, 'fractional breaks retained');
    toggle_break($s, 920);
    my $r2 = finish_shift($s, 940, '2026-01-01 08:14:00');
    is($r2->{rest}, 235.75, 'finish during break');
    $r2->{task} = '=1+1';
    is_deeply([totals([$r, $r2], '=1+1')], [604.25, 235.75], 'per-task totals');
    is_deeply([totals([$r, $r2])], [1207.25, 451.5], 'complete totals');
    is(hms(360123), '100:02:03', 'long durations never wrap after 24 hours');
    is_deeply(decode_book(book_bytes([$r, $r2])), [$r, $r2], 'UTF-8 log round trip');
    like(csv_bytes([$r, $r2]), qr/\xef\xbb\xbf.*\r\n"Caf\xc3\xa9, ""book""",/, 'UTF-8 and CSV quote escaping');
    like(csv_bytes([$r2]), qr/"'=1\+1"/, 'spreadsheet formula guard');
    ok(!eval { task_name('   '); 1 }, 'empty task rejected');
    ok(!eval { begin_shift('test', -1, 1, $t); 1 }, 'negative goal rejected');
    ok(!eval { decode_book('{"format":"shift-clock/1","records":[{}]}'); 1 }, 'malformed entry rejected');
    my $tmp = File::Temp->newdir;
    my $dest = "$tmp/shift log.json";
    write_bytes($dest, book_bytes([]));
    write_bytes($dest, book_bytes([$r]));
    is_deeply(read_book($dest), [$r], 'save, replace and reopen');
    Test::More::done_testing();
}

if (@ARGV == 1 && $ARGV[0] eq '--self-test') { self_test(); exit }
my $smoke = @ARGV == 1 && $ARGV[0] eq '--smoke-test';
die "Usage: perl shift-clock.pl [--self-test | --smoke-test]\n" if @ARGV && !$smoke;
@ARGV = ();

require Wx;
Wx->import(':everything');
require Wx::Event;
Wx::Event->import(qw(EVT_BUTTON EVT_TIMER EVT_CLOSE EVT_LIST_ITEM_SELECTED EVT_LIST_ITEM_DESELECTED));
my $app = Wx::SimpleApp->new;
my $frame = Wx::Frame->new(undef, -1, 'Shift Clock', [-1,-1], [940,620]);
$frame->SetMinSize([760,500]);
my $panel = Wx::Panel->new($frame,-1);
my $layout = Wx::BoxSizer->new(wxVERTICAL());
my $header = Wx::BoxSizer->new(wxHORIZONTAL());
my $controls = Wx::BoxSizer->new(wxHORIZONTAL());
my $actions = Wx::BoxSizer->new(wxHORIZONTAL());
sub label { Wx::StaticText->new($panel, -1, $_[0]) }
sub button { Wx::Button->new($panel, -1, $_[0]) }
sub in_row {
    my ($row,$widget,$stretch) = @_;
    $row->Add($widget, $stretch // 0, wxALIGN_CENTER_VERTICAL() | wxRIGHT(), 8);
}
sub stack {
    my ($widget, $stretch) = @_;
    $layout->Add($widget, $stretch // 0, wxEXPAND() | wxLEFT() | wxRIGHT() | wxTOP(), 12);
}
my $task = Wx::ComboBox->new($panel, -1, '', [-1,-1], [-1,-1], [], wxCB_DROPDOWN());
$task->SetToolTip('Enter a project or task, or reuse a name from the current log.');
my $goal = Wx::SpinCtrl->new($panel, -1, '25', [-1,-1], [-1,-1], wxSP_ARROW_KEYS(), 0, 1440, 25);
$goal->SetToolTip('A reminder after this many minutes of work. Use zero to switch it off.');
in_row($header, label('Task'));
in_row($header, $task, 1);
in_row($header, label('Goal (minutes)'));
in_row($header, $goal);
stack($header);

my $display = label('Work 00:00:00    Break 00:00:00');
my $font = $display->GetFont;
$font->SetPointSize(20);
$display->SetFont($font);
stack($display);
my $progress = Wx::Gauge->new($panel, -1, 1000);
stack($progress);
my $state = label('Enter a task to start. A goal of zero turns off the reminder.');
stack($state);
my ($start,$pause,$finish) = map { button($_) } ('&Start', '&Pause', '&Finish');
in_row($controls,$_) for ($start,$pause,$finish);
$controls->AddStretchSpacer(1);
my $totals = label('Total work 00:00:00    Break 00:00:00');
in_row($controls,$totals);
stack($controls);
stack(label('Completed sessions'));
my $history = Wx::ListCtrl->new($panel, -1, [-1,-1], [-1,-1], wxLC_REPORT() | wxLC_SINGLE_SEL());
my $col = 0;
for my $spec (['Task',200], ['Started',165], ['Finished',165], ['Work',90], ['Break',90], ['Goal',90]) {
    $history->InsertColumn($col++, $spec->[0], wxLIST_FORMAT_LEFT(), $spec->[1]);
}
stack($history,1);
my $summary = label('Select a session to see all time logged for that task.');
stack($summary);
my ($open,$save,$export,$remove) = map { button($_) } ('&Open log...', 'Save &log as...', '&Export CSV...', '&Delete session');
in_row($actions,$_) for ($open,$save,$export);
$actions->AddStretchSpacer(1);
in_row($actions,$remove);
stack($actions);
$layout->AddSpacer(12);
$panel->SetSizer($layout);
$frame->CreateStatusBar;
$frame->SetStatusText('New log. Finish each session before saving or exporting.');
my ($current,$dirty,$reminded,$smoke_error);
my $rows = [];
my $timer = Wx::Timer->new($frame);
my $selected = sub {
    return $history->GetNextItem(-1, wxLIST_NEXT_ALL(), wxLIST_STATE_SELECTED());
};
my $selection = sub {
    my $i = $selected->();
    $remove->Enable(!$current && $i >= 0);
    if ($i >= 0 && defined $rows->[$i]) {
        my ($w,$r) = totals($rows, $rows->[$i]{task});
        $summary->SetLabel(sprintf('Selected task across this log    Work %s    Break %s', hms($w), hms($r)));
    } else {
        $summary->SetLabel('Select a session to see all time logged for that task.');
    }
};
my $update = sub {
    my ($w,$b) = $current ? elapsed($current, now()) : (0,0);
    $display->SetLabel(sprintf('Work %s    Break %s', hms($w), hms($b)));
    my $target = $current ? $current->{goal} : 0;
    $progress->SetValue(!$target ? 0 : $w >= $target ? 1000 : int(1000 * $w / $target));
    if ($current) {
        my $status = $current->{phase} eq 'work' ? 'Working' : 'On break';
        if ($target && $w >= $target) {
            $status .= '    Goal reached. The clock continues until you finish.';
            if (!$reminded) { $reminded = 1; Wx::Bell() }
        } elsif ($target) {
            $status .= '    Remaining ' . hms($target - int($w));
        }
        $state->SetLabel($status);
    } else {
        $state->SetLabel('Choose a task to start. A goal of zero turns off the reminder.');
    }
    my ($work,$rest) = totals($rows);
    $totals->SetLabel(sprintf('Log total    Work %s    Break %s', hms($work+$w), hms($rest+$b)));
};
my $refresh = sub {
    $start->Enable(!$current);
    $task->Enable(!$current);
    $goal->Enable(!$current);
    $pause->Enable(!!$current);
    $pause->SetLabel($current && $current->{phase} eq 'rest' ? '&Resume' : '&Pause');
    $finish->Enable(!!$current);
    $open->Enable(!$current);
    $save->Enable(!$current && (@$rows || $dirty));
    $export->Enable(!$current && !!@$rows);
    $frame->SetTitle(($dirty || $current ? '* ' : '') . 'Shift Clock');
    $selection->();
    $update->();
    $panel->Layout;
};
my $relist = sub {
    my $name = $task->GetValue;
    $task->Clear;
    my %seen;
    $history->DeleteAllItems;
    for my $row (@$rows) {
        my $i = $history->InsertStringItem($history->GetItemCount, $row->{task});
        my $j = 1;
        for my $v ($row->{start}, $row->{end}, hms($row->{work}), hms($row->{rest}),
                   $row->{goal} ? hms($row->{goal}) : '-') {
            $history->SetItem($i,$j++,$v);
        }
        $task->Append($row->{task}) unless $seen{$row->{task}}++;
    }
    $task->SetValue($name);
    $history->EnsureVisible($#$rows) if @$rows;
    $refresh->();
};
my $error_box = sub { Wx::MessageBox($_[0], 'Shift Clock', wxOK() | wxICON_ERROR(), $frame) };
my $confirm = sub {
    return Wx::MessageBox($_[0], 'Shift Clock', wxYES_NO() | wxNO_DEFAULT() | wxICON_QUESTION(), $frame) == wxYES();
};
my $pick = sub {
    my ($title,$is_save,$csv) = @_;
    my $wildcard = $csv ? 'CSV files (*.csv)|*.csv' : 'Shift Clock logs (*.json)|*.json';
    my $dialog = Wx::FileDialog->new($frame, $title, '', $is_save ? ($csv ? 'work-log.csv' : 'shift-log.json') : '',
        $wildcard, $is_save ? wxFD_SAVE() | wxFD_OVERWRITE_PROMPT() : wxFD_OPEN() | wxFD_FILE_MUST_EXIST());
    my $path = $dialog->ShowModal == wxID_OK() ? $dialog->GetPath : undef;
    $dialog->Destroy;
    return $path;
};
my $store = sub {
    my ($csv) = @_;
    my $path = $pick->($csv ? 'Export completed sessions' : 'Save work log', 1, $csv);
    return 0 unless defined $path;
    if (!eval { write_bytes($path, $csv ? csv_bytes($rows) : book_bytes($rows)); 1 }) {
        $error_box->($@);
        return 0;
    }
    $dirty = 0 unless $csv;
    $frame->SetStatusText(($csv ? 'Exported CSV to ' : 'Saved ') . $path);
    $refresh->();
    return 1;
};
my $can_leave = sub {
    return 1 unless $dirty;
    my $answer = Wx::MessageBox('Save changes to the log before continuing?', 'Shift Clock',
        wxYES_NO() | wxCANCEL() | wxICON_QUESTION(), $frame);
    return 1 if $answer == wxNO();
    return $answer == wxYES() ? $store->(0) : 0;
};
my $start_action = sub {
    $current = eval { begin_shift($task->GetValue, $goal->GetValue, now(), local_stamp(time)) };
    if (!$current) { $error_box->($@); $task->SetFocus; return }
    $reminded = 0;
    $frame->SetStatusText('Pause to record a break. Finish to add this session to your log.');
    $refresh->();
};
my $pause_action = sub { toggle_break($current, now()); $refresh->() };
my $finish_action = sub {
    push @$rows, finish_shift($current, now(), local_stamp(time));
    $dirty = 1;
    $current = undef;
    $relist->();
    $frame->SetStatusText('Session added. Save the log to keep it for another day.');
};
EVT_BUTTON($frame,$start,$start_action);
EVT_BUTTON($frame,$pause,$pause_action);
EVT_BUTTON($frame,$finish,$finish_action);
EVT_BUTTON($frame,$save,sub { $store->(0) });
EVT_BUTTON($frame,$export,sub { $store->(1) });
EVT_BUTTON($frame,$open,sub {
    return unless $can_leave->();
    my $path = $pick->('Open work log',0,0);
    return unless defined $path;
    my $loaded = eval { read_book($path) };
    if (!$loaded) { $error_box->($@); return }
    $rows = $loaded;
    $dirty = 0;
    $task->SetValue('');
    $relist->();
    $frame->SetStatusText('Opened ' . $path);
});
EVT_BUTTON($frame,$remove,sub {
    my $i = $selected->();
    return if $i < 0 || !$confirm->("Delete the selected session from this log?\n$rows->[$i]{task}    $rows->[$i]{start}");
    splice @$rows, $i, 1;
    $dirty = 1;
    $relist->();
    $frame->SetStatusText('Session removed. Save the log to keep this change.');
});
EVT_LIST_ITEM_SELECTED($frame, $history, $selection);
EVT_LIST_ITEM_DESELECTED($frame, $history, $selection);
EVT_CLOSE($frame,sub {
    my ($window,$event) = @_;
    if ($event->CanVeto) {
        if ($current) {
            if (!$confirm->('Finish the active session and continue closing?')) { $event->Veto; return }
            $finish_action->();
        }
        if (!$can_leave->()) { $event->Veto; return }
    }
    $timer->Stop;
    $event->Skip;
});
my $step = 0;
EVT_TIMER($frame,$timer->GetId, sub {
    $update->() if $current;
    return unless $smoke;
    my $ok = eval {
        ++$step;
        if ($step == 1) { $task->SetValue('Test project'); $start_action->() }
        if ($step == 2) { $pause_action->(); die 'pause failed' unless $current->{phase} eq 'rest' }
        if ($step == 3) { $pause_action->() }
        if ($step == 4) {
            $finish_action->();
            die 'history mismatch' unless $history->GetItemCount == 1 && $rows->[0]{work} > 0 && $rows->[0]{rest} > 0;
        }
        1;
    };
    $smoke_error = $@ unless $ok;
    if ($step == 4 || !$ok) {
        $timer->Stop;
        $frame->Destroy;
    }
});
$refresh->();
$frame->Centre;
$frame->Show(1);
$task->SetFocus;
$timer->Start(250);
$timer->IsRunning or die "Cannot start the display timer.\n";
$app->MainLoop;
die $smoke_error if $smoke_error;
if ($smoke) { die "Smoke test closed early.\n" unless $step == 4; print "Shift Clock GUI smoke passed\n" }
