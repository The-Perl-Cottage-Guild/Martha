#!/usr/bin/env perl
use strict;
use warnings;
use utf8;
use feature 'unicode_strings';
use File::Basename qw(basename dirname);
use File::Spec;
use File::Temp qw(tempfile tempdir);
use Encode qw(encode decode FB_CROAK LEAVE_SRC);
use Digest::SHA qw(sha256_hex);

# The same document operations are used by the editor and the headless tests.
sub new_note {
    return { text => '', bom => 0, eol => ($^O eq 'MSWin32' ? "\r\n" : "\n") };
}

sub read_bytes {
    my ($path) = @_;
    die "Choose a regular file.\n" unless -f $path;
    open my $fh, '<:raw', $path or die "Cannot open $path\n$!\n";
    my $bytes = '';
    while (1) {
        my $n = read($fh, my $block, 65536);
        die "Cannot read $path\n$!\n" unless defined $n;
        last unless $n;
        $bytes .= $block;
    }
    close $fh or die "Cannot close $path\n$!\n";
    return $bytes;
}

sub normal_lines {
    my ($text) = @_;
    $text =~ s/\r\n?/\n/g;
    return $text;
}

sub load_note {
    my ($path) = @_;
    my $raw = read_bytes($path);
    my $digest = sha256_hex($raw);
    my $bom = $raw =~ s/^\xEF\xBB\xBF//;
    my $text = eval { decode('UTF-8', $raw, FB_CROAK | LEAVE_SRC) };
    die "This is not valid UTF-8 text. Convert a copy to UTF-8 first.\n"
        if !defined $text || $text =~ /\0/;
    my ($ending) = $text =~ /(\r\n?|\n)/;
    return {
        path => $path, digest => $digest, text => normal_lines($text),
        bom => $bom, eol => $ending // new_note()->{eol},
    };
}

sub destination_digest {
    my ($path) = @_;
    die "Choose a destination that is not a symbolic link.\n" if -l $path;
    return -e $path ? sha256_hex(read_bytes($path)) : '';
}

sub store_note {
    my ($note, $text, $path, $expected) = @_;
    die "A destination fingerprint is required.\n" unless defined $expected;
    die "Remove null characters before saving.\n" if $text =~ /\0/;
    my $output = normal_lines($text);
    $output =~ s/\n/$note->{eol}/g;
    my $bytes = ($note->{bom} ? "\xEF\xBB\xBF" : '') .
                encode('UTF-8', $output, FB_CROAK | LEAVE_SRC);
    my ($fh, $tmp) = tempfile('.field-notes-XXXXXX', DIR => dirname($path), UNLINK => 0);
    my $ok = eval {
        binmode $fh, ':raw' or die "Cannot set binary mode. $!\n";
        print {$fh} $bytes or die "Cannot write the temporary file. $!\n";
        close $fh or die "Cannot finish writing. $!\n";
        if ($expected ne '' && $^O ne 'MSWin32') {
            my $mode = (stat $path)[2];
            die "Cannot preserve file permissions. $!\n"
                unless defined($mode) && chmod($mode & 0777, $tmp);
        }
        die "The destination changed on disk. Use Save As to keep both versions.\n"
            unless $expected eq destination_digest($path);
        rename $tmp, $path or die "Cannot replace $path\n$!\n";
        1;
    };
    if (!$ok) {
        my $error = $@;
        close $fh if defined fileno $fh;
        unlink $tmp;
        die $error;
    }
    return { %$note, text => normal_lines($text), path => $path, digest => sha256_hex($bytes) };
}

sub counts {
    my ($text) = @_;
    my $words = () = $text =~ /[\p{L}\p{N}][\p{L}\p{M}\p{N}_'’\-]*/g;
    return ($words, length($text), 1 + ($text =~ tr/\n//));
}

sub pattern {
    my ($term, $exact) = @_;
    die "Enter text to find.\n" if !length $term;
    return $exact ? qr/\Q$term\E/ : qr/\Q$term\E/i;
}

sub next_span {
    my ($text, $re, $offset) = @_;
    pos($text) = $offset;
    return ($-[0], $+[0], 0) if $text =~ /$re/g;
    return ($-[0], $+[0], 1) if $offset && $text =~ /$re/;
    return;
}

sub replace_every {
    my ($text, $re, $value) = @_;
    my $count = $text =~ s/$re/$value/g;
    return ($text, 0 + $count);
}

sub self_test {
    my $num = 0;
    my $check = sub {
        my ($ok, $name) = @_;
        ++$num;
        die "not ok $num - $name\n" unless $ok;
        print "ok $num - $name\n";
    };
    my $dir = tempdir(CLEANUP => 1);
    my $file = File::Spec->catfile($dir, 'Notes 1.txt');
    my $doc = store_note({bom => 1, eol => "\r\n"}, "Café\n雨 😀\n", $file, '');
    $check->(read_bytes($file) eq encode('UTF-8', "\x{feff}Café\r\n雨 😀\r\n"), 'UTF-8 with BOM and CRLF');
    my $copy = load_note($file);
    $check->($copy->{text} eq $doc->{text} && $copy->{eol} eq "\r\n" && $copy->{bom}, 'decode and normalize');
    $check->(join(',', counts("Café\n雨 😀\n")) eq '2,9,3', 'Unicode counts');
    my $re = pattern('a.+', 0);
    $check->(join(',', next_span('A.+ a.+', $re, 3)) eq '4,7,0', 'literal case-insensitive search');
    $check->(join(',', next_span('A.+ a.+', $re, 7)) eq '0,3,1', 'wrap at end');
    my ($replaced, $n) = replace_every('A.+ a.+', pattern('a.+', 1), '$1');
    $check->($n == 1 && $replaced eq 'A.+ $1', 'case-sensitive literal replacement');
    $check->(!eval { pattern('', 0); 1 }, 'empty query rejected');
    my $updated = store_note($copy, 'revised', $file, $copy->{digest});
    $check->(load_note($file)->{text} eq 'revised', 'save over own unmodified file');
    my $stale = eval { store_note($doc, 'old', $file, $doc->{digest}); 1 };
    $check->(!$stale && load_note($file)->{text} eq 'revised', 'concurrent edit stays on disk');
    $check->(!eval { store_note(new_note(), 'new', $file, ''); 1 }, 'new file cannot overwrite another');
    my $bad = File::Spec->catfile($dir, 'bad.txt');
    open my $fh, '>:raw', $bad or die $!;
    print {$fh} "\xff";
    close $fh or die $!;
    $check->(!eval { load_note($bad); 1 }, 'invalid UTF-8 rejected');
    my $blank = store_note(new_note(), '', File::Spec->catfile($dir, 'blank.txt'), '');
    $check->(load_note($blank->{path})->{text} eq '', 'zero-byte file');
    print "1..$num\n";
}

# Windows text controls count native CRLF pairs and UTF-16 code units.
# Translate via a physical line and column instead of using a Perl offset directly.
sub native_position {
    my ($ctrl, $text, $offset) = @_;
    my $prefix = substr($text, 0, $offset);
    my $line = $prefix =~ tr/\n//;
    my $tail = substr($prefix, rindex($prefix, "\n") + 1);
    my $column = $^O eq 'MSWin32' ? length(encode('UTF-16LE', $tail)) / 2 : length($tail);
    return $ctrl->XYToPosition($column, $line);
}

sub run_editor {
    my ($smoke, $initial) = @_;
    require Wx;
    require Wx::Event;
    my $app = Wx::SimpleApp->new;
    my $any = Wx::wxID_ANY();
    my $frame = Wx::Frame->new(undef, $any, 'Field Notes', [-1,-1], [880,620]);
    $frame->SetMinSize([610,360]);
    my $panel = Wx::Panel->new($frame, $any);
    my $editor = Wx::TextCtrl->new($panel, $any, '', [-1,-1], [-1,-1],
        Wx::wxTE_MULTILINE() | Wx::wxTE_DONTWRAP());
    $editor->SetName('Document');
    my $status = $frame->CreateStatusBar(2);
    $status->SetStatusWidths(-1, -1);
    my $find = Wx::TextCtrl->new($panel, $any, '', [-1,-1], [155,-1], Wx::wxTE_PROCESS_ENTER());
    my $with = Wx::TextCtrl->new($panel, $any, '', [-1,-1], [155,-1]);
    $find->SetName('Find text');
    $with->SetName('Replacement text');
    my $case = Wx::CheckBox->new($panel, $any, 'Match &case');
    my $next = Wx::Button->new($panel, $any, '&Next');
    my $one = Wx::Button->new($panel, $any, '&Replace');
    my $all = Wx::Button->new($panel, $any, 'Replace &all');
    my $v = Wx::BoxSizer->new(Wx::wxVERTICAL());
    $v->Add($editor, 1, Wx::wxEXPAND() | Wx::wxALL(), 8);
    for my $row (['&Find', $find, $case, $next], ['Re&place with', $with, $one, $all]) {
        my $h = Wx::BoxSizer->new(Wx::wxHORIZONTAL());
        my $label = Wx::StaticText->new($panel, $any, $row->[0], [-1,-1], [104,-1]);
        for my $i (0..3) {
            $h->Add($i ? $row->[$i] : $label, $i == 1 ? 1 : 0,
                Wx::wxALIGN_CENTER_VERTICAL() | Wx::wxRIGHT(), 8);
        }
        $v->Add($h, 0, Wx::wxEXPAND() | Wx::wxLEFT() | Wx::wxBOTTOM(), 8);
    }
    $panel->SetSizer($v);
    my $doc = new_note();
    my $body = sub { normal_lines($editor->GetValue) };
    my $dirty = sub { $body->() ne $doc->{text} };
    my $message = sub { $status->SetStatusText($_[0], 0) };
    my $error = sub { Wx::MessageBox("$_[0]", 'Field Notes', Wx::wxOK() | Wx::wxICON_ERROR(), $frame) };
    my $refresh = sub {
        my $text = $body->();
        my $title = $doc->{path} ? basename($doc->{path}) : 'Untitled';
        $frame->SetTitle(($text ne $doc->{text} ? '* ' : '') . "$title - Field Notes");
        $status->SetStatusText(sprintf('%d words   %d characters   %d lines   UTF-8', counts($text)), 1);
    };
    my $load = sub {
        $doc = shift;
        $editor->SetValue($doc->{text});
        $editor->SetInsertionPoint(0);
        $editor->SetFocus;
        $refresh->();
        $message->($doc->{path} // 'New document');
    };
    my $choose = sub {
        my ($save) = @_;
        my $path = $doc->{path};
        my $dialog = Wx::FileDialog->new($frame, $save ? 'Save As' : 'Open UTF-8 text',
            $path ? dirname($path) : '', $save ? ($path ? basename($path) : 'Notes.txt') : '',
            'Text files (*.txt)|*.txt|Markdown (*.md)|*.md|All files (*.*)|*.*',
            $save ? Wx::wxFD_SAVE() : Wx::wxFD_OPEN() | Wx::wxFD_FILE_MUST_EXIST());
        my $result = $dialog->ShowModal == Wx::wxID_OK() ? $dialog->GetPath : undef;
        $dialog->Destroy;
        return $result;
    };
    my $save = sub {
        my ($as) = @_;
        my $path = $as || !$doc->{path} ? $choose->(1) : $doc->{path};
        return 0 unless defined $path;
        my $same = defined($doc->{path}) && ($^O eq 'MSWin32' ?
            lc($path) eq lc($doc->{path}) : $path eq $doc->{path});
        my $expected = eval { $same ? $doc->{digest} : destination_digest($path) };
        if ($@) { $error->($@); return 0 }
        if (!$same && length($expected)) {
            return 0 unless Wx::MessageBox("Replace the existing file?\n$path", 'Confirm Save As',
                Wx::wxYES_NO() | Wx::wxNO_DEFAULT() | Wx::wxICON_WARNING(), $frame) == Wx::wxYES();
        }
        my $saved = eval { store_note($doc, $body->(), $path, $expected) };
        if (!$saved) { $error->($@); return 0 }
        $doc = $saved;
        $refresh->();
        $message->("Saved $path");
        return 1;
    };
    my $may_leave = sub {
        return 1 unless $dirty->();
        my $title = $doc->{path} ? basename($doc->{path}) : 'Untitled';
        my $answer = Wx::MessageBox("Save changes to $title?", 'Unsaved changes',
            Wx::wxYES_NO() | Wx::wxCANCEL() | Wx::wxICON_QUESTION(), $frame);
        return 1 if $answer == Wx::wxNO();
        return $save->(0) if $answer == Wx::wxYES();
        return 0;
    };
    my $open = sub {
        my $path = shift // $choose->(0);
        return unless defined $path && $may_leave->();
        my $note = eval { load_note($path) };
        if (!$note) { $error->($@); return }
        $load->($note);
    };
    my $search = sub {
        my ($action) = @_;
        my $term = $find->GetValue;
        if (!length $term) { $message->('Enter text to find'); $find->SetFocus; return }
        my $re = pattern($term, $case->GetValue);
        my $text = $body->();
        if ($action eq 'all') {
            my ($result, $count) = replace_every($text, $re, $with->GetValue);
            $editor->Replace(0, $editor->GetLastPosition, $result) if $count;
            $message->("$count replacements");
            $editor->SetFocus;
            return;
        }
        if ($action eq 'one' && $editor->GetStringSelection =~ /\A$re\z/) {
            my ($a, $b) = $editor->GetSelection;
            $editor->Replace($a, $b, $with->GetValue);
            $editor->SetFocus;
            $message->('Selection replaced');
            return;
        }
        my (undef, $end) = $editor->GetSelection;
        my $offset = length normal_lines($editor->GetRange(0, $end));
        my ($a, $b, $wrapped) = next_span($text, $re, $offset);
        if (!defined $a) { $message->('No match found'); return }
        my ($start, $stop) = map { native_position($editor, $text, $_) } ($a, $b);
        $editor->SetFocus;
        $editor->SetSelection($start, $stop);
        $editor->ShowPosition($start);
        $message->($wrapped ? 'Found from the beginning' : 'Match selected');
    };
    my $bar = Wx::MenuBar->new;
    my $menu = sub {
        my ($name, @items) = @_;
        my $m = Wx::Menu->new;
        for my $item (@items) {
            if (!$item) { $m->AppendSeparator; next }
            my ($label, $handler) = @$item;
            my $id = Wx::NewId();
            $m->Append($id, $label);
            Wx::Event::EVT_MENU($frame, $id, sub { $handler->() });
        }
        $bar->Append($m, $name);
    };
    $menu->('&File',
        ["&New\tCtrl+N", sub { $load->(new_note()) if $may_leave->() }],
        ["&Open...\tCtrl+O", sub { $open->() }],
        ["&Save\tCtrl+S", sub { $save->(0) }],
        ["Save &As...\tCtrl+Shift+S", sub { $save->(1) }],
        undef, ["E&xit\tAlt+F4", sub { $frame->Close }]);
    my $edit_action = sub {
        my $method = shift;
        return sub {
            my $focus = Wx::Window::FindFocus();
            my $ctrl = $focus && $focus->isa('Wx::TextCtrl') ? $focus : $editor;
            $ctrl->$method();
        };
    };
    $menu->('&Edit',
        ["&Undo\tCtrl+Z", $edit_action->('Undo')], ["&Redo\tCtrl+Y", $edit_action->('Redo')],
        undef, ["Cu&t\tCtrl+X", $edit_action->('Cut')], ["&Copy\tCtrl+C", $edit_action->('Copy')],
        ["&Paste\tCtrl+V", $edit_action->('Paste')], ["Select &All\tCtrl+A", $edit_action->('SelectAll')],
        undef, ["&Find\tCtrl+F", sub { $find->SetFocus; $find->SelectAll }],
        ["Find &Next\tF3", sub { $search->('next') }],
        ["Re&place\tCtrl+H", sub { $with->SetFocus; $with->SelectAll }]);
    $frame->SetMenuBar($bar);
    Wx::Event::EVT_TEXT($frame, $editor->GetId, sub { $refresh->(); $message->($dirty->() ? 'Unsaved changes' : 'Ready') });
    Wx::Event::EVT_TEXT_ENTER($frame, $find->GetId, sub { $search->('next') });
    Wx::Event::EVT_BUTTON($frame, $next->GetId, sub { $search->('next') });
    Wx::Event::EVT_BUTTON($frame, $one->GetId, sub { $search->('one') });
    Wx::Event::EVT_BUTTON($frame, $all->GetId, sub { $search->('all') });
    Wx::Event::EVT_CLOSE($frame, sub {
        my ($window, $event) = @_;
        if (!$may_leave->() && $event->CanVeto) { $event->Veto; return }
        $event->Skip;
    });
    $frame->Centre;
    $frame->Show(1);
    $load->($doc);
    $open->(File::Spec->rel2abs($initial)) if defined $initial;
    my ($timer, $failure);
    if ($smoke) {
        $timer = Wx::Timer->new($frame, Wx::NewId());
        Wx::Event::EVT_TIMER($frame, $timer->GetId, sub {
            eval {
                $editor->SetValue("First line\nRain and sun");
                $editor->SetInsertionPoint(0);
                $find->SetValue('rain');
                $search->('next');
                die "Search failed\n" unless $editor->GetStringSelection eq 'Rain';
                $with->SetValue('Cloud');
                $search->('one');
                die "Replacement failed\n" unless $body->() eq "First line\nCloud and sun" && $dirty->();
                1;
            } or $failure = $@ || "GUI smoke test failed\n";
            $frame->Destroy;
        });
        $timer->Start(200, 1);
    }
    $app->MainLoop;
    die $failure if $failure;
    print "Field Notes GUI smoke test passed\n" if $smoke;
}

my $arg = shift @ARGV;
if (@ARGV || defined($arg) && $arg eq '--help') {
    print "Usage: field-notes.pl [file | --self-test | --smoke-test]\n";
    exit(@ARGV ? 2 : 0);
}
if (defined($arg) && $arg eq '--self-test') {
    self_test();
} else {
    my $smoke = defined($arg) && $arg eq '--smoke-test';
    run_editor($smoke, $smoke ? undef : $arg);
}
