#!/usr/bin/env perl
use v5.20;
use strict;
use warnings;
use POSIX qw(isfinite);

# Desk Calculator. All UI and arithmetic live in this file.
# Keep parser tests runnable on a build host with no display.
my $PI = 4 * atan2(1, 1);
my %precedence = ('+' => 10, '-' => 10, '*' => 20, '/' => 20, '^' => 40);
my %functions = map { $_ => 1 } qw(sin cos tan sqrt log ln exp abs);

sub checked_number {
    my ($n) = @_;
    die "The result is outside the supported numeric range.\n" unless isfinite($n);
    return $n;
}

sub display_number {
    my ($value) = @_;
    return $value == 0 ? '0' : sprintf('%.14g', $value);
}

sub apply_function {
    my ($name, $x, $degrees) = @_;
    if ($name eq 'sqrt') {
        die "Square root requires a nonnegative number.\n" if $x < 0;
        return sqrt $x;
    }
    if ($name eq 'ln' || $name eq 'log') {
        die "Logarithms require a positive number.\n" if $x <= 0;
        return $name eq 'ln' ? log($x) : log($x) / log(10);
    }
    return abs $x if $name eq 'abs';
    return checked_number(exp($x)) if $name eq 'exp';

    $x *= ($PI / 180) if $degrees;
    return sin $x if $name eq 'sin';
    return cos $x if $name eq 'cos';
    die "Tangent is undefined at this angle.\n" if abs(cos $x) < 1e-14;
    return sin($x) / cos($x);
}

sub operate {
    my ($a, $op, $b) = @_;
    return $a + $b if $op eq '+';
    return $a - $b if $op eq '-';
    return $a * $b if $op eq '*';
    if ($op eq '/') {
        die "Cannot divide by zero.\n" if $b == 0;
        return $a / $b;
    }
    die "Zero cannot be raised to a negative power.\n" if $a == 0 && $b < 0;
    die "Use a whole exponent with a negative base.\n" if $a < 0 && int($b) != $b;
    return $a ** $b;
}

# Precedence-climbing parser. A power groups right to left, before a unary sign.
# User input is data only and is never executed as Perl code.
sub parse_value {
    my ($p, $minimum, $depth) = @_;
    die "Simplify the expression. It is nested too deeply.\n" if $depth > 48;
    my $tokens = $p->{tokens};
    my $word = shift @$tokens;
    my $n;
    if ($word eq '+' || $word eq '-') {
        $n = parse_value($p, 30, $depth + 1);
        $n = -$n if $word eq '-';
    }
    elsif ($word eq '(' || $functions{$word}) {
        if ($word ne '(') {
            die "Use parentheses after $word.\n" unless shift(@$tokens) eq '(';
        }
        $n = parse_value($p, 0, $depth + 1);
        die "A closing parenthesis is missing.\n" unless shift(@$tokens) eq ')';
        $n = apply_function($word, $n, $p->{degrees}) unless $word eq '(';
    }
    elsif ($word eq 'pi')  { $n = $PI }
    elsif ($word eq 'e')   { $n = exp(1) }
    elsif ($word eq 'ans') { $n = $p->{answer} }
    elsif ($word =~ /^[0-9.]/) { $n = checked_number(0 + $word) }
    elsif ($word =~ /^[a-z]/) { die "Unknown name '$word'.\n" }
    else { die "A number or expression is missing.\n" }

    while (1) {
        my $op = $tokens->[0];
        if ($op eq '%') {
            shift @$tokens;
            $n /= 100;
            next;
        }
        last unless exists $precedence{$op} && $precedence{$op} >= $minimum;
        shift @$tokens;
        my $right = parse_value($p, $precedence{$op} + ($op eq '^' ? 0 : 1), $depth + 1);
        $n = checked_number(operate($n, $op, $right));
    }
    return checked_number($n);
}

sub calculate {
    my ($text, $degrees, $answer) = @_;
    die "Enter an expression first.\n" unless $text =~ /\S/;
    die "Limit the expression to 512 characters.\n" if length($text) > 512;
    my @tokens;
    pos($text) = 0;
    while (pos($text) < length $text) {
        next if $text =~ /\G\s+/gc;
        if ($text =~ /\G((?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[Ee][+-]?[0-9]+)?|[a-zA-Z]+|[()+*\/%^-])/gc) {
            push @tokens, lc $1;
        }
        else {
            die "Unexpected character at position " . (pos($text) + 1) . ".\n";
        }
    }
    push @tokens, ''; # End marker
    my $n = parse_value({tokens => \@tokens, degrees => $degrees, answer => $answer}, 0, 0);
    die "Unexpected ')'.\n" if $tokens[0] eq ')';
    die "Add an operator before '$tokens[0]'.\n" if length $tokens[0];
    return $n;
}

sub new_session { return {answer => 0, memory => 0, history => []} }

sub record_result {
    my ($state, $text, $degrees) = @_;
    my $prior = $state->{answer};
    my $value = calculate($text, $degrees, $prior);
    $state->{answer} = $value;
    # A replay must use the answer at the time of the original calculation.
    my $previous = sprintf('%.17g', $prior);
    $text =~ s/\bans\b/($previous)/ig;
    unshift @{$state->{history}}, [$text, $degrees, display_number($value)];
    pop @{$state->{history}} if @{$state->{history}} > 100;
    return $value;
}

sub adjust_memory {
    my ($state, $sign) = @_;
    $state->{memory} = checked_number($state->{memory} + $sign * $state->{answer});
}

sub self_test {
    my $count = 0;
    my $check = sub {
        my ($ok, $description) = @_;
        die "Failed: $description\n" unless $ok;
        print 'ok ', ++$count, " - $description\n";
    };
    for my $case (
        ['2 + 3 * 4', 14], ['(2 + 3) * 4', 20], ['2^3^2', 512],
        ['-2^2', -4], ['(-2)^2', 4], ['2^-3', 0.125], ['10 - 2 - 5', 3],
        ['sin(30) + cos(60)', 1], ['tan(45)', 1], ['sin(pi/2)', 1, 0],
        ['log(1000) + ln(e)', 4], ['exp(0) + abs(-5)', 6],
        ['sqrt(3^2+4^2)', 5], ['1.5E2 * 7.5%', 11.25],
        ['.5+1e-3', 0.501], ['ANS*3', 15], ['2 * -(3+2)', -10]
    ) {
        my ($text, $expected, $degrees) = @$case;
        my $got = calculate($text, $degrees // 1, 5);
        $check->(abs($got-$expected) < 1e-10, $text);
    }
    for my $bad ('', '1/0', '1+)2', '2(3)', '2^', '3+4)', 'tan(90)', 'sqrt(-1)',
                 'ln(0)', '1.3.2', '0^-1', '(-4)^.5', 'fake(1)', 'sin 2', '1e400',
                 '1; exit', '(' x 55 . '1' . ')' x 55) {
        my $ok = eval { calculate($bad, 1, 0); 1 };
        $check->(!$ok && length($@), "reject invalid input [$bad]");
    }
    my $s = new_session();
    record_result($s, '2+3', 1);
    adjust_memory($s, 1);
    record_result($s, 'ans*2', 1);
    adjust_memory($s, -1);
    $check->($s->{memory} == -5, 'add and subtract results in memory');
    my $replay = $s->{history}[0];
    $check->(calculate($replay->[0], $replay->[1], 999) == 10, 'freeze Ans on replay');
    eval { record_result($s, '1/0', 1) };
    $check->($s->{answer} == 10 && @{$s->{history}} == 2, 'invalid expression preserves state');
    record_result($s, "$_", 0) for 1..105;
    $check->(@{$s->{history}} == 100 && $s->{history}[-1][0] eq '6', 'rolling tape');
    print "1..$count\n";
}

sub run_window {
    my ($smoke) = @_;
    require Wx;
    Wx->import(qw(:everything));
    require Wx::Event;
    my $app = Wx::SimpleApp->new;
    my $frame = Wx::Frame->new(undef, -1, 'Desk Calculator');
    my $panel = Wx::Panel->new($frame, -1);
    my $outer = Wx::BoxSizer->new(wxVERTICAL());
    my $root = Wx::BoxSizer->new(wxVERTICAL());
    my $row = Wx::BoxSizer->new(wxHORIZONTAL());
    my $state = new_session();

    my $label = sub { Wx::StaticText->new($panel, -1, $_[0]) };
    my $button = sub {
        my ($caption, $handler, $tip) = @_;
        my $b = Wx::Button->new($panel, -1, $caption);
        $b->SetToolTip($tip) if defined $tip;
        Wx::Event::EVT_BUTTON($panel, $b, sub { $handler->() });
        return $b;
    };

    my $angle = Wx::Choice->new($panel, -1, [-1,-1], [-1,-1], ['Degrees','Radians']);
    $angle->SetSelection(0);
    my $memory = $label->('Memory  0');
    $row->Add($label->('Angle'), 0, wxALIGN_CENTER_VERTICAL() | wxRIGHT(), 8);
    $row->Add($angle, 0, wxRIGHT(), 15);
    $row->Add($memory, 1, wxALIGN_CENTER_VERTICAL(), 0);
    $root->Add($row, 0, wxEXPAND() | wxBOTTOM(), 10);

    my $input = Wx::TextCtrl->new($panel, -1, '', [-1,-1], [-1,-1], wxTE_PROCESS_ENTER());
    $input->SetToolTip('Try 125 * (1 + 8.25%) or sqrt(3^2 + 4^2). Press Enter to calculate.');
    my $result = Wx::TextCtrl->new($panel, -1, '0', [-1,-1], [-1,-1], wxTE_READONLY() | wxTE_RIGHT());
    my $font = $result->GetFont;
    $font->SetPointSize($font->GetPointSize + 6);
    $result->SetFont($font);
    $root->Add($label->('Expression'), 0, wxBOTTOM(), 4);
    $root->Add($input, 0, wxEXPAND() | wxBOTTOM(), 8);
    my $answer_row = Wx::BoxSizer->new(wxHORIZONTAL());
    $answer_row->Add($label->('Last result'), 0, wxALIGN_CENTER_VERTICAL() | wxRIGHT(), 10);
    $answer_row->Add($result, 1, wxEXPAND() | wxRIGHT(), 6);
    $answer_row->Add($button->('Copy result', sub {
        $result->SetFocus;
        $result->SetSelection(0, -1);
        $result->Copy;
        $input->SetFocus;
    }, 'Copy the last successful result to the clipboard'), 0, wxEXPAND(), 0);
    $root->Add($answer_row, 0, wxEXPAND() | wxBOTTOM(), 10);

    my $list = Wx::ListBox->new($panel, -1, [-1,-1], [-1,120], [], wxLB_SINGLE() | wxLB_HSCROLL());
    $frame->CreateStatusBar(1);
    my $message = sub { $frame->SetStatusText($_[0]) };
    $message->('Type an expression and press Enter. Use * to multiply.');
    my $show_error = sub {
        my ($error) = @_;
        chomp $error;
        $message->($error);
        $input->SetFocus;
    };
    my $completed;
    Wx::Event::EVT_TEXT($panel, $input, sub { $completed = undef; $_[1]->Skip });
    my $compute = sub {
        my $degrees = $angle->GetSelection == 0;
        my $value = eval { record_result($state, $input->GetValue, $degrees) };
        if ($@) { $show_error->($@); return }
        my $last = $state->{history}[0];
        $result->SetValue($last->[2]);
        $list->Insert(($degrees ? 'DEG' : 'RAD') . "   $last->[0] = $last->[2]", 0);
        $list->Delete(100) if $list->GetCount > 100;
        $list->SetSelection(0);
        $message->('Result stored in Ans. Double-click a history item to edit it.');
        $input->SetFocus;
        $completed = $input->GetValue;
        $input->SetSelection(0,-1);
        return $value;
    };
    Wx::Event::EVT_TEXT_ENTER($panel, $input, sub { $compute->() });

    my $recall = sub {
        my $index = $list->GetSelection;
        if ($index < 0) { $message->('Select a calculation first.'); return }
        my ($text, $degrees) = @{$state->{history}[$index]};
        $angle->SetSelection($degrees ? 0 : 1);
        $input->SetValue($text);
        $input->SetInsertionPointEnd;
        $input->SetFocus;
        $message->('Expression and angle mode restored. Press Enter to calculate again.');
    };
    Wx::Event::EVT_LISTBOX_DCLICK($panel, $list, sub { $recall->() });

    my $press = sub {
        my ($key) = @_;
        if ($key eq '=') { $compute->(); return }
        if ($key eq 'Clear') {
            $input->Clear;
            $message->('Expression cleared. Memory and the last result are unchanged.');
        }
        elsif ($key =~ /^M[+C-]$/) {
            if ($key eq 'MC') { $state->{memory} = 0 }
            else {
                eval { adjust_memory($state, $key eq 'M+' ? 1 : -1) };
                if ($@) { $show_error->($@); return }
            }
            $memory->SetLabel('Memory  ' . display_number($state->{memory}));
            $message->('Memory updated.');
        }
        elsif ($key eq 'MR') { $input->WriteText('(' . sprintf('%.17g', $state->{memory}) . ')') }
        else {
            my $selected = $input->GetStringSelection;
            if (defined $completed && $completed eq $selected && $completed eq $input->GetValue) {
                # Chaining from a result must not re-evaluate any earlier Ans token.
                $selected = 'Ans';
            }
            my $insert = $key;
            if ($functions{$key}) {
                $insert = $key . '(' . (length($selected) ? $selected . ')' : '');
            }
            elsif ($key =~ /^[+*\/^%\-]$/ && length($selected)) {
                $insert = '(' . $selected . ')' . $key;
            }
            $input->WriteText($insert);
        }
        $input->SetFocus;
    };
    my %hints = (
        'M+' => 'Add the last result to memory', 'M-' => 'Subtract the last result from memory',
        MR => 'Insert the stored value', MC => 'Reset memory to zero',
        Ans => 'Use the last successful result', '%' => 'Divide the preceding value by 100',
        '^' => 'Raise to a power', '=' => 'Calculate (Enter)', log => 'Base 10 logarithm',
        ln => 'Natural logarithm', Clear => 'Clear the expression only',
    );
    my $keys = Wx::GridSizer->new(6, 6, 4, 4);
    for my $caption (
        qw(MC MR M+ M- Ans Clear),
        qw(sin cos tan sqrt ln log),
        '7', '8', '9', '/', '(', ')',
        '4', '5', '6', '*', '^', '%',
        '1', '2', '3', '-', 'pi', 'e',
        '0', '.', 'abs', '+', 'exp', '='
    ) {
        my $key = $caption;
        $keys->Add($button->($key, sub { $press->($key) }, $hints{$key}), 1, wxEXPAND(), 0);
    }
    $root->Add($keys, 0, wxEXPAND() | wxBOTTOM(), 12);
    my $history = Wx::BoxSizer->new(wxHORIZONTAL());
    $history->Add($label->('History   (last 100)'), 1, wxALIGN_CENTER_VERTICAL(), 0);
    $history->Add($button->('Recall', $recall), 0, wxRIGHT(), 6);
    $history->Add($button->('Clear history', sub {
        $state->{history} = [];
        $list->Clear;
        $message->('History cleared.');
        $input->SetFocus;
    }), 0, 0, 0);
    $root->Add($history, 0, wxEXPAND() | wxBOTTOM(), 5);
    $root->Add($list, 1, wxEXPAND(), 0);
    $outer->Add($root, 1, wxEXPAND() | wxALL(), 14);
    $panel->SetSizer($outer);
    my $frame_layout = Wx::BoxSizer->new(wxVERTICAL());
    $frame_layout->Add($panel, 1, wxEXPAND(), 0);
    $frame->SetSizerAndFit($frame_layout);
    $frame->SetMinSize($frame->GetSize);
    $frame->Centre;
    $frame->Show(1);
    $input->SetFocus;

    my ($timer, $passed);
    if ($smoke) {
        $timer = Wx::Timer->new($frame);
        Wx::Event::EVT_TIMER($frame, $timer->GetId, sub {
            $input->SetValue('sqrt(3^2 + 4^2)');
            $compute->();
            $press->('M+');
            $press->('Clear');
            $recall->();
            $passed = $list->GetCount == 1 && $result->GetValue eq '5'
                && $state->{memory} == 5 && $input->GetValue eq 'sqrt(3^2 + 4^2)';
            $frame->Close(1);
        });
        $timer->Start(400, 1);
    }
    $app->MainLoop;
    die "Desk Calculator GUI check failed\n" if $smoke && !$passed;
    print "Desk Calculator GUI check passed\n" if $smoke;
}

if (@ARGV == 1 && $ARGV[0] eq '--self-test') { self_test(); exit 0 }
die "Usage: desk-calculator.pl [--self-test | --smoke-test]\n"
    if @ARGV && (@ARGV != 1 || $ARGV[0] ne '--smoke-test');
run_window(scalar @ARGV);
