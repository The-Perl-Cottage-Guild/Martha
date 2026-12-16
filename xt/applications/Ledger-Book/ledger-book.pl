#!/usr/bin/env perl
use strict;
use warnings;
use Encode qw(encode);
use Fcntl qw(O_WRONLY O_CREAT O_EXCL);
use File::Basename qw(fileparse);
use File::Spec;
use File::Temp ();
use JSON::PP ();
use POSIX qw(strftime);

# All money in the ledger is signed integer cents. Only the entry form
# and the display/export boundaries deal with decimal strings.
use constant MAX_ROWS => 10_000;
use constant MAX_BYTES => 32 * 1024 * 1024;

sub clean_text {
    my ($value, $name, $limit) = @_;
    die "$name is required.\n" if !defined($value) || ref($value);
    $value =~ s/^\s+|\s+$//g;
    die "$name is required.\n" unless length $value;
    die "$name must fit on one line of at most $limit characters.\n"
        if $value =~ /[\p{Cc}\p{Zl}\p{Zp}]/ || length($value) > $limit;
    return "$value";
}

sub valid_date {
    my ($s) = @_;
    die "Use a date in YYYY-MM-DD format.\n"
        unless defined($s) && !ref($s) && $s =~ /\A([0-9]{4})-([0-9]{2})-([0-9]{2})\z/;
    my ($year, $month, $day) = ($1, $2, $3);
    my $leap = $year % 4 == 0 && ($year % 100 != 0 || $year % 400 == 0);
    my @days = (0, 31, $leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31);
    die "Enter a real calendar date.\n" unless $year && $month >= 1 && $month <= 12
        && $day >= 1 && $day <= $days[$month];
    return "$s";
}

sub cents {
    my ($s) = @_;
    $s = clean_text($s, 'Amount', 12);
    die "Enter a positive amount up to 9999999.99, for example 42.50.\n"
        unless $s =~ /\A([0-9]{1,7})(?:\.([0-9]{1,2}))?\z/;
    my $value = $1 * 100 + substr(($2 // '') . '00', 0, 2);
    die "Amount must be greater than zero.\n" unless $value;
    return $value;
}

sub money {
    my ($signed) = @_;
    my $digits = sprintf('%03d', abs($signed));
    substr($digits, -2, 0, '.');
    return ($signed < 0 ? '-' : '') . $digits;
}

sub transaction {
    my ($date, $description, $category, $amount) = @_;
    die "Invalid transaction value in cents.\n" unless defined($amount) && !ref($amount)
        && $amount =~ /\A-?[1-9][0-9]{0,8}\z/;
    return {
        date => valid_date($date),
        description => clean_text($description, 'Description', 180),
        category => clean_text($category, 'Category', 48),
        cents => 0 + $amount,
    };
}

sub examples {
    return [
        transaction('2026-02-03', 'Bookcase deposit, Ellis family', 'Commissions', 47500),
        transaction('2026-02-05', 'Oak boards and trim', 'Materials', -16835),
        transaction('2026-02-06', 'Workshop electricity', 'Utilities', -6320),
        transaction('2026-02-08', 'Repair two dining chairs', 'Repairs', 13500),
        transaction('2026-02-09', 'Brass hinges', 'Materials', -1640),
        transaction('2026-02-13', 'Bookcase final payment', 'Commissions', 47500),
        transaction('2026-02-14', 'Van rental for delivery', 'Transport', -5800),
    ];
}

# Keep original array indices, even with identical dates and active filters.
sub matching {
    my ($rows, $query) = @_;
    my $needle = lc($query);
    return sort { $rows->[$a]{date} cmp $rows->[$b]{date} || $a <=> $b }
        grep { index(lc(join(' ', @{$rows->[$_]}{qw(date description category)})), $needle) >= 0 }
        0 .. $#$rows;
}

sub totals {
    my ($rows, @indices) = @_;
    my ($income, $expense) = (0, 0);
    for my $i (@indices) {
        my $v = $rows->[$i]{cents};
        if ($v > 0) { $income += $v } else { $expense -= $v }
    }
    return ($income, $expense, $income - $expense);
}

sub columns {
    my ($r) = @_;
    return (@$r{qw(date description category)},
        $r->{cents} > 0 ? money($r->{cents}) : '',
        $r->{cents} < 0 ? money(-$r->{cents}) : '');
}

sub csv_field {
    my ($text) = @_;
    # Guard formula prefixes, including whitespace, formatting marks and
    # full-width variants, even though every field is also quoted.
    $text = "'$text" if $text =~ /\A[\s\p{Cf}]*[=+\-\@\x{FF1D}\x{FF0B}\x{FF0D}\x{FF20}]/;
    $text =~ s/"/""/g;
    return qq{"$text"};
}

sub csv_bytes {
    my ($rows, @indices) = @_;
    my $text = "\x{FEFF}Date,Description,Category,Income,Expense\r\n";
    for my $i (@indices) {
        $text .= join(',', map { csv_field($_) } columns($rows->[$i])) . "\r\n";
    }
    return encode('UTF-8', $text);
}

sub ledger_bytes {
    my ($rows) = @_;
    die "This ledger is limited to 10,000 entries.\n" if @$rows > MAX_ROWS;
    return JSON::PP->new->utf8->canonical->pretty->encode({
        format => 'ledger-book-1', currency => 'USD', entries => $rows,
    });
}

sub load_ledger {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "Cannot open $path. $!\n";
    my $bytes = '';
    while (1) {
        my $count = read($fh, my $block, 65536);
        die "Read failed. $!\n" unless defined $count;
        last unless $count;
        $bytes .= $block;
        die "File exceeds 32 MiB.\n" if length($bytes) > MAX_BYTES;
    }
    close $fh or die "Cannot close $path. $!\n";
    my $data = eval { JSON::PP->new->utf8->max_depth(6)->decode($bytes) };
    die "Choose a Ledger Book JSON file.\n" unless ref($data) eq 'HASH'
        && ($data->{format} // '') eq 'ledger-book-1' && ($data->{currency} // '') eq 'USD'
        && ref($data->{entries}) eq 'ARRAY';
    die "Too many entries in this file.\n" if @{$data->{entries}} > MAX_ROWS;
    my @rows;
    for my $row (@{$data->{entries}}) {
        my $number = 1 + @rows;
        die "Entry $number is invalid.\n" unless ref($row) eq 'HASH';
        my $valid = eval { transaction(@$row{qw(date description category cents)}) };
        die "Entry $number. $@" unless $valid;
        push @rows, $valid;
    }
    return \@rows;
}

sub write_new {
    my ($path, $bytes) = @_;
    sysopen my $fh, $path, O_WRONLY | O_CREAT | O_EXCL, 0600
        or die "Cannot create $path. $!\nChoose a new filename in a writable folder.\n";
    my $ok = eval {
        binmode $fh, ':raw' or die "Cannot set file mode. $!\n";
        print {$fh} $bytes or die "Write failed. $!\n";
        close $fh or die "Could not finish saving. $!\n";
        1;
    };
    unless ($ok) {
        my $error = $@;
        close $fh if defined fileno $fh;
        unlink $path or $error .= "A partial file remains at $path.\n";
        die $error;
    }
}

sub next_name {
    my ($dir, $base, $ext) = @_;
    return "$base.$ext" unless -e File::Spec->catfile($dir, "$base.$ext");
    my $n = $base =~ s/-([0-9]{1,6})\z// ? $1 + 1 : 2;
    ++$n while -e File::Spec->catfile($dir, "$base-$n.$ext");
    return "$base-$n.$ext";
}

sub self_test {
    my $count = 0;
    my $check = sub {
        my ($ok, $label) = @_;
        die "FAILED: $label\n" unless $ok;
        ++$count;
    };
    $check->(cents('0.01') == 1 && cents('42.5') == 4250 && cents('7') == 700, 'parse cents');
    $check->(money(-1) eq '-0.01' && money(0) eq '0.00' && money(1000) eq '10.00', 'format cents');
    for my $bad ('-1', '0', '0.00', '1.234', '1e3', '1,000', '10000000') {
        $check->(!eval { cents($bad); 1 }, "reject amount $bad");
    }
    $check->(valid_date('2000-02-29') eq '2000-02-29', 'leap year');
    for my $bad ('1900-02-29', '2025-02-29', '2024-04-31', '2026-00-01') {
        $check->(!eval { valid_date($bad); 1 }, "reject date $bad");
    }
    my $rows = examples();
    my @all = matching($rows, '');
    $check->(join(',', totals($rows, @all)) eq '108500,30595,77905', 'example totals');
    my @subset = matching($rows, 'MaterialS');
    $check->(join(',', @subset) eq '1,4' && (totals($rows, @subset))[2] == -18475, 'filtered totals');
    $check->(join(',', totals($rows, matching($rows, 'absent'))) eq '0,0,0', 'empty display');
    $rows->[$subset[0]] = transaction('2026-02-20', 'Fittings', 'Materials', -10);
    splice @$rows, $subset[1], 1;
    $check->(join(',', matching($rows, 'Materials')) eq '1' && (matching($rows, ''))[-1] == 1, 'edit and delete by filtered index');
    push @$rows, transaction('2026-02-01', qq{=SUM("1",2)}, "Caf\x{e9}", 101);
    my $csv = csv_bytes($rows, $#$rows);
    $check->(index($csv, qq{"'=SUM(""1"",2)","Caf\xc3\xa9","1.01",""\r\n}) >= 0, 'UTF-8 CSV escaped');
    for my $unsafe ('+1', '-1', '@call', " \t=1", "\x{FEFF}\x{FF1D}X") {
        $check->(substr(csv_field($unsafe), 0, 2) eq qq{"'}, 'neutralize spreadsheet formula');
    }
    my $dir = File::Temp::tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile($dir, 'test ledger.json');
    my $bytes = ledger_bytes($rows);
    write_new($path, $bytes);
    $check->(!eval { write_new($path, 'overwrite'); 1 }, 'block overwrite');
    $check->(ledger_bytes(load_ledger($path)) eq $bytes, 'reload unchanged ledger');
    $check->(next_name($dir, 'test ledger', 'json') eq 'test ledger-2.json', 'number next snapshot');
    my $bad = File::Spec->catfile($dir, 'bad.json');
    write_new($bad, '{"format":"ledger-book-1","currency":"USD","entries":[{}]}');
    $check->(!eval { load_ledger($bad); 1 }, 'reject incomplete file');
    print "Ledger Book self-test passed ($count checks).\n";
}

sub edit_entry {
    my ($frame, $old) = @_;
    my $dialog = Wx::Dialog->new($frame, -1, $old ? 'Edit transaction' : 'Add transaction');
    my $outer = Wx::BoxSizer->new(Wx::wxVERTICAL());
    my $grid = Wx::FlexGridSizer->new(0, 2, 8, 10);
    $grid->AddGrowableCol(1);
    my $date = Wx::TextCtrl->new($dialog, -1, $old ? $old->{date} : strftime('%Y-%m-%d', localtime));
    my $desc = Wx::TextCtrl->new($dialog, -1, $old ? $old->{description} : '', [-1,-1], [310,-1]);
    my $cat = Wx::TextCtrl->new($dialog, -1, $old ? $old->{category} : '');
    my $type = Wx::Choice->new($dialog, -1, [-1,-1], [-1,-1], ['Expense', 'Income']);
    $type->SetSelection($old && $old->{cents} > 0 ? 1 : 0);
    my $amount = Wx::TextCtrl->new($dialog, -1, $old ? money(abs($old->{cents})) : '');
    for my $pair (['&Date (YYYY-MM-DD)', $date], ['D&escription', $desc],
        ['&Category', $cat], ['&Type', $type], ['&Amount (USD)', $amount]) {
        $grid->Add(Wx::StaticText->new($dialog, -1, $pair->[0]), 0, Wx::wxALIGN_CENTER_VERTICAL());
        $grid->Add($pair->[1], 1, Wx::wxEXPAND());
    }
    $outer->Add($grid, 1, Wx::wxALL() | Wx::wxEXPAND(), 14);
    $outer->Add($dialog->CreateButtonSizer(Wx::wxOK() | Wx::wxCANCEL()), 0, Wx::wxALL() | Wx::wxEXPAND(), 10);
    $dialog->SetSizerAndFit($outer);
    $dialog->CentreOnParent;
    $desc->SetFocus;
    my $result;
    while ($dialog->ShowModal == Wx::wxID_OK()) {
        $result = eval {
            transaction($date->GetValue, $desc->GetValue, $cat->GetValue,
                cents($amount->GetValue) * ($type->GetSelection == 1 ? 1 : -1));
        };
        last if $result;
        Wx::MessageBox($@, 'Check transaction', Wx::wxOK() | Wx::wxICON_WARNING(), $dialog);
    }
    $dialog->Destroy;
    return $result;
}

sub run_gui {
    my ($smoke) = @_;
    require Wx;
    require Wx::Event;
    my $app = Wx::SimpleApp->new;
    my $frame = Wx::Frame->new(undef, -1, 'Ledger Book', [-1,-1], [925,570]);
    my $panel = Wx::Panel->new($frame, -1);
    my $box = Wx::BoxSizer->new(Wx::wxVERTICAL());
    my $wide = Wx::wxALL() | Wx::wxEXPAND();
    my $tool = Wx::BoxSizer->new(Wx::wxHORIZONTAL());
    my %button;
    for my $pair ([new=>'&New'], [open=>'&Open...'], [save=>'Save &As...'],
                  [export=>'E&xport shown CSV...'], [add=>'A&dd...'], [edit=>'&Edit...'], [remove=>'&Remove...']) {
        my ($id, $label) = @$pair;
        $tool->AddStretchSpacer(1) if $id eq 'add';
        $button{$id} = Wx::Button->new($panel, -1, $label);
        $tool->Add($button{$id}, 0, Wx::wxALL(), 3);
    }
    $box->Add($tool, 0, $wide, 6);
    my $status = Wx::StaticText->new($panel, -1, '');
    $box->Add($status, 0, $wide, 9);
    my $search = Wx::BoxSizer->new(Wx::wxHORIZONTAL());
    $search->Add(Wx::StaticText->new($panel, -1, '&Filter by date, description or category'), 0, Wx::wxALIGN_CENTER_VERTICAL());
    my $filter = Wx::TextCtrl->new($panel, -1, '');
    $search->Add($filter, 1, Wx::wxLEFT() | Wx::wxRIGHT(), 8);
    $button{clear} = Wx::Button->new($panel, -1, '&Clear');
    $search->Add($button{clear}, 0);
    $box->Add($search, 0, $wide, 9);
    my $list = Wx::ListCtrl->new($panel, -1, [-1,-1], [-1,-1],
        Wx::wxLC_REPORT() | Wx::wxLC_SINGLE_SEL() | Wx::wxLC_HRULES());
    my @headers = ('Date', 'Description', 'Category', 'Income (USD)', 'Expense (USD)');
    my @width = (110, 260, 150, 125, 125);
    for my $i (0..$#headers) {
        $list->InsertColumn($i, $headers[$i], $i > 2 ? Wx::wxLIST_FORMAT_RIGHT() : Wx::wxLIST_FORMAT_LEFT(), $width[$i]);
    }
    $box->Add($list, 1, $wide, 9);
    my $summary = Wx::StaticText->new($panel, -1, '');
    $box->Add($summary, 0, $wide, 9);
    $panel->SetSizer($box);
    my $shell = Wx::BoxSizer->new(Wx::wxVERTICAL());
    $shell->Add($panel, 1, Wx::wxEXPAND());
    $frame->SetSizer($shell);
    $frame->SetMinSize([810,385]);

    my $rows = examples();
    my ($dirty, $title, $dir, $base) = (0, 'Example workshop', '', 'workshop');
    my @shown;
    my $selection = sub {
        my $i = $list->GetNextItem(-1, Wx::wxLIST_NEXT_ALL(), Wx::wxLIST_STATE_SELECTED());
        return $i >= 0 ? $shown[$i] : undef;
    };
    my $selected_buttons = sub {
        my $valid = defined($selection->()) ? 1 : 0;
        $button{edit}->Enable($valid);
        $button{remove}->Enable($valid);
    };
    my $refresh = sub {
        $list->Freeze;
        $list->DeleteAllItems;
        @shown = matching($rows, $filter->GetValue);
        for my $i (0..$#shown) {
            my @values = columns($rows->[$shown[$i]]);
            $list->InsertStringItem($i, $values[0]);
            $list->SetItem($i, $_, $values[$_]) for 1..4;
        }
        $list->Thaw;
        $selected_buttons->();
        $button{export}->Enable(@shown ? 1 : 0);
        $button{add}->Enable(@$rows < MAX_ROWS ? 1 : 0);
        my @amounts = map { money($_) } totals($rows, @shown);
        $summary->SetLabel(sprintf('Showing %d of %d     Income %s     Expenses %s     Net %s USD', scalar @shown, scalar @$rows, @amounts));
        $status->SetLabel($title eq 'Example workshop' ? 'Example workshop records. Choose New for an empty ledger or Save As to keep this example.'
            : 'Save As keeps all entries in a new file. CSV export uses only the rows shown.');
        $frame->SetTitle(($dirty ? '* ' : '') . $title . ' - Ledger Book');
        $panel->Layout;
    };
    my $report = sub { Wx::MessageBox($_[0], 'Ledger Book', Wx::wxOK() | Wx::wxICON_ERROR(), $frame) };
    my $save = sub {
        my ($csv) = @_;
        my $ext = $csv ? 'csv' : 'json';
        my $dialog = Wx::FileDialog->new($frame, $csv ? 'Export shown rows to a new CSV' : 'Save all entries to a new file',
            $dir, next_name($dir, $base, $ext), $csv ? 'CSV files (*.csv)|*.csv' : 'Ledger JSON (*.json)|*.json', Wx::wxFD_SAVE());
        my $path = $dialog->ShowModal == Wx::wxID_OK() ? $dialog->GetPath : '';
        $dialog->Destroy;
        return 0 unless length $path;
        $path .= ".$ext" unless $path =~ /\.\Q$ext\E\z/i;
        unless (eval { write_new($path, $csv ? csv_bytes($rows, @shown) : ledger_bytes($rows)); 1 }) {
            $report->($@);
            return 0;
        }
        unless ($csv) {
            ($base, $dir) = fileparse($path, qr/\.json\z/i);
            $title = "$base.json";
            $dirty = 0;
            $refresh->();
        }
        $status->SetLabel($csv ? 'Exported shown rows. The ledger is unchanged.' : 'Saved all entries. Previous files are unchanged.');
        return 1;
    };
    my $can_leave = sub {
        return 1 unless $dirty;
        my $answer = Wx::MessageBox("Save changes to $title before continuing?\nNo discards the unsaved changes.", 'Unsaved ledger',
            Wx::wxYES_NO() | Wx::wxCANCEL() | Wx::wxICON_QUESTION(), $frame);
        return $save->(0) if $answer == Wx::wxYES();
        return $answer == Wx::wxNO();
    };
    my $edit = sub {
        my ($i) = @_;
        my $row = edit_entry($frame, defined($i) ? $rows->[$i] : undef) or return;
        if (defined $i) { $rows->[$i] = $row } else { push @$rows, $row }
        $dirty = 1;
        $refresh->();
        $status->SetLabel('Entry recorded outside the current filter. Choose Clear to see all rows.')
            unless scalar(matching_count($row, $filter->GetValue));
    };
    my $bind = sub { Wx::Event::EVT_BUTTON($panel, $button{$_[0]}, $_[1]) };
    $bind->(save => sub { $save->(0) });
    $bind->(export => sub { $save->(1) });
    $bind->(new => sub {
        return unless $can_leave->();
        ($rows, $dirty, $title, $base) = ([], 0, 'Untitled ledger', 'ledger');
        $filter->ChangeValue('');
        $refresh->();
    });
    $bind->(open => sub {
        my $dialog = Wx::FileDialog->new($frame, 'Open ledger', $dir, '', 'Ledger JSON (*.json)|*.json',
            Wx::wxFD_OPEN() | Wx::wxFD_FILE_MUST_EXIST());
        my $path = $dialog->ShowModal == Wx::wxID_OK() ? $dialog->GetPath : '';
        $dialog->Destroy;
        return unless length $path;
        my $loaded = eval { load_ledger($path) };
        unless ($loaded) { $report->($@); return }
        return unless $can_leave->();
        ($base, $dir) = fileparse($path, qr/\.json\z/i);
        ($rows, $dirty, $title) = ($loaded, 0, "$base.json");
        $filter->ChangeValue('');
        $refresh->();
    });
    $bind->(clear => sub { $filter->SetValue(''); $filter->SetFocus });
    $bind->(add => sub { $edit->(undef) });
    my $edit_selected = sub { my $i = $selection->(); $edit->($i) if defined $i };
    $bind->(edit => $edit_selected);
    $bind->(remove => sub {
        my $i = $selection->();
        return unless defined $i;
        my $r = $rows->[$i];
        return unless Wx::MessageBox("Remove this transaction?\n$r->{date}  $r->{description}\n" . money($r->{cents}) . ' USD',
            'Remove transaction', Wx::wxYES_NO() | Wx::wxNO_DEFAULT() | Wx::wxICON_WARNING(), $frame) == Wx::wxYES();
        splice @$rows, $i, 1;
        $dirty = 1;
        $refresh->();
    });
    Wx::Event::EVT_TEXT($panel, $filter, $refresh);
    Wx::Event::EVT_LIST_ITEM_SELECTED($panel, $list, $selected_buttons);
    Wx::Event::EVT_LIST_ITEM_DESELECTED($panel, $list, $selected_buttons);
    Wx::Event::EVT_LIST_ITEM_ACTIVATED($panel, $list, $edit_selected);
    Wx::Event::EVT_CLOSE($frame, sub {
        my ($window, $event) = @_;
        if ($event->CanVeto && !$can_leave->()) { $event->Veto; return }
        $event->Skip;
    });
    $refresh->();
    $frame->Centre;
    $frame->Show(1);
    my ($timer, $smoke_passed);
    if ($smoke) {
        $timer = Wx::Timer->new($frame);
        Wx::Event::EVT_TIMER($frame, $timer->GetId, sub {
            $filter->ChangeValue('materials');
            $refresh->();
            $smoke_passed = $list->GetItemCount == 2 && $summary->GetLabel =~ /-184[.]75/;
            $frame->Close(1);
        });
        $timer->Start(350, 1);
    }
    $app->MainLoop;
    die "Ledger Book GUI smoke test failed.\n" if $smoke && !$smoke_passed;
    print "Ledger Book GUI smoke test passed.\n" if $smoke;
}

sub matching_count {
    my ($row, $text) = @_;
    my @matches = matching([$row], $text);
    return scalar @matches;
}

if (!@ARGV) { run_gui(0) }
elsif (@ARGV == 1 && $ARGV[0] eq '--self-test') { self_test() }
elsif (@ARGV == 1 && $ARGV[0] eq '--smoke-test') { run_gui(1) }
else {
    print "Usage: ledger-book.pl [--self-test | --smoke-test | --help]\n";
    exit(@ARGV == 1 && $ARGV[0] eq '--help' ? 0 : 2);
}
