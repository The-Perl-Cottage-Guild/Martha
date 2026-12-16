#!/usr/bin/env perl
use strict;
use warnings;

our $VERSION = '1.0.0';

# The complete, fictional track. Every row is an observation six hours
# after the previous one. Latitudes are north and longitudes are west.
my @track = (
    # lat  lon   kt   hPa
    [17.2, 55.0, 25, 1009],
    [17.5, 56.6, 30, 1006],
    [17.9, 58.2, 35, 1004],
    [18.5, 59.7, 40, 1001],
    [19.2, 61.1, 45,  998],
    [20.0, 62.4, 50,  995],
    [20.9, 63.6, 60,  989],
    [21.9, 64.7, 65,  984],
    [23.0, 65.6, 75,  977],
    [24.2, 66.3, 85,  970],
    [25.5, 66.7, 90,  964],
    [26.9, 66.8, 95,  960],
    [28.3, 66.5, 90,  965],
    [29.7, 65.8, 80,  973],
    [31.1, 64.6, 70,  979],
    [32.5, 62.9, 60,  987],
    [33.8, 60.7, 50,  995],
    [35.0, 58.0, 40, 1001],
);
my @levels = ('Depression', 'Storm', 'Hurricane');
my @ink    = ([73, 183, 232], [67, 220, 181], [255, 168, 83]);
my @zoom   = (1, 1.5, 2.5, 4);

sub level { return $_[0] < 34 ? 0 : $_[0] < 64 ? 1 : 2 }
sub stamp { return sprintf '%02d Sep %02dZ', 6 + int($_[0] / 4), 6 * ($_[0] % 4) }

sub description {
    my ($i) = @_;
    my ($n, $w, $wind, $pressure) = @{$track[$i]};
    return sprintf '#%02d    %s    |    %.1f N   %.1f W    |    %s    %d kt    %d hPa',
        $i + 1, stamp($i), $n, $w, $levels[level($wind)], $wind, $pressure;
}

# Linear plotting grid with a fixed longitude correction near 26 N.
# Keep these transforms independent of Wx so CI can test hit detection.
sub view {
    my ($width, $height, $i, $magnification) = @_;
    my ($south, $north, $east, $west) = (90, -90, 180, -180);
    for my $r (@track) {
        $south = $r->[0] if $r->[0] < $south;
        $north = $r->[0] if $r->[0] > $north;
        $east  = $r->[1] if $r->[1] < $east;
        $west  = $r->[1] if $r->[1] > $west;
    }
    my $xscale = $width  / (0.9 * ($west - $east + 3));
    my $yscale = $height / ($north - $south + 3);
    my $scale = ($xscale < $yscale ? $xscale : $yscale) * $magnification;
    return {
        w => $width, h => $height, sx => 0.9 * $scale, sy => $scale,
        n => $magnification == 1 ? ($south + $north) / 2 : $track[$i][0],
        west => $magnification == 1 ? ($east + $west) / 2 : $track[$i][1],
    };
}

sub project {
    my ($v, $n, $west) = @_;
    return (int($v->{w} / 2 + ($v->{west} - $west) * $v->{sx}),
            int($v->{h} / 2 + ($v->{n} - $n) * $v->{sy}));
}

sub nearest {
    my ($v, $x, $y, $radius) = @_;
    my $best = $radius * $radius;
    my $found;
    for my $i (0 .. $#track) {
        my ($px, $py) = project($v, @{$track[$i]});
        next if $px < 0 || $px >= $v->{w} || $py < 0 || $py >= $v->{h};
        my $d = ($px - $x)**2 + ($py - $y)**2;
        if ($d <= $best) { ($found, $best) = ($i, $d) }
    }
    return $found;
}

sub self_test {
    my $count = 0;
    my $check = sub {
        my ($ok, $name) = @_;
        ++$count;
        die "not ok $count - $name\n" unless $ok;
        print "ok $count - $name\n";
    };
    $check->(@track == 18 && stamp(0) eq '06 Sep 00Z' && stamp(17) eq '10 Sep 06Z',
             '18 six-hour advisories span midnight correctly');
    $check->(join(',', map { level($_) } (33, 34, 63, 64)) eq '0,1,1,2',
             'wind categories change at 34 and 64 kt');
    $check->(scalar(description(11) =~ /#12.*08 Sep 18Z.*26\.9 N.*66\.8 W.*Hurricane.*95 kt.*960 hPa/),
             'peak observation matches the displayed values');
    for my $size ([360, 300], [1000, 400], [450, 800]) {
        my ($w, $h) = @$size;
        my $v = view($w, $h, 0, 1);
        my $good = 1;
        for my $i (0 .. $#track) {
            my ($x, $y) = project($v, @{$track[$i]});
            my $hit = nearest($v, $x, $y, 10);
            $good = 0 unless defined $hit && $hit == $i;
        }
        $check->($good, "all points fit and select correctly at ${w}x$h");
        $check->(!defined(nearest($v, 0, 0, 10)), 'empty space leaves selection alone');
    }
    my $v = view(600, 400, 11, 4);
    my ($x, $y) = project($v, @{$track[11]});
    my ($x2, $y2) = project($v, @{$track[12]});
    $check->($x == 300 && $y == 200 && $x2 > $x && $y2 < $y,
             'zoom centers the selection with east right and north up');
    print "1..$count\n";
    return 0;
}

# Explicit runtime loads let the computational checks run without a display.
my $smoke = @ARGV == 1 && $ARGV[0] eq '--smoke-test';
exit self_test() if @ARGV == 1 && $ARGV[0] eq '--self-test';
die "Usage: storm-track.pl [--self-test | --smoke-test]\n" if @ARGV && !$smoke;
@ARGV = ();
require Wx;
Wx->import(qw(:everything));
require Wx::Event;

sub colour { return Wx::Colour->new(@_) }
sub brush  { return Wx::Brush->new($_[0], Wx::wxSOLID()) }
sub pen    { return Wx::Pen->new($_[0], $_[1], Wx::wxSOLID()) }

sub paint_track {
    my ($canvas, $selected, $z) = @_;
    my $dc = Wx::PaintDC->new($canvas);
    my ($width, $height) = $canvas->GetClientSizeWH;
    my $sea = colour(16, 40, 61);
    my $white = colour(246, 250, 255);
    $dc->SetBackground(brush($sea));
    $dc->Clear;
    $dc->SetFont($canvas->GetFont);
    my ($label_w, $line_h) = $dc->GetTextExtent('88 W');
    my ($left, $top) = ($label_w + 12, 10);
    my ($w, $h) = ($width - $left - $label_w / 2 - 8, $height - $top - 2 * $line_h - 28);
    return if $w < 100 || $h < 100;
    my $v = view(int($w), int($h), $selected, $zoom[$z]);
    $dc->SetPen(pen(colour(44, 79, 103), 1));
    $dc->SetTextForeground(colour(180, 207, 222));
    my $step = 1;
    $step *= 2 while $step * $v->{sx} < $label_w + 13;
    for (my $lon = 0; $lon <= 180; $lon += $step) {
        my ($x) = project($v, 0, $lon);
        next if $x < 0 || $x >= $w;
        $dc->DrawLine($left + $x, $top, $left + $x, $top + $h);
        $dc->DrawText("$lon W", $left + $x - int($label_w / 2), $top + $h + 4);
    }
    for (my $lat = 0; $lat <= 90; $lat += $step) {
        my (undef, $y) = project($v, $lat, 0);
        next if $y < 0 || $y >= $h;
        $dc->DrawLine($left, $top + $y, $left + $w, $top + $y);
        $dc->DrawText("$lat N", 5, $top + $y - int($line_h / 2));
    }
    $dc->SetClippingRegion($left, $top, $w, $h);
    my @pts = map { my ($x, $y) = project($v, @$_); [$left + $x, $top + $y] } @track;
    for my $i (1 .. $#pts) {
        $dc->SetPen(pen($i <= $selected ? $white : colour(106, 137, 157), 2));
        $dc->DrawLine(@{$pts[$i-1]}, @{$pts[$i]});
    }
    $dc->SetPen(pen($sea, 1));
    for my $i (0 .. $#pts) {
        $dc->SetBrush(brush(colour(@{$ink[level($track[$i][2])]})));
        $dc->DrawCircle(@{$pts[$i]}, 5);
    }
    $dc->SetPen(pen($white, 3));
    $dc->SetBrush(brush(colour(@{$ink[level($track[$selected][2])]})));
    $dc->DrawCircle(@{$pts[$selected]}, 8);
    $dc->DestroyClippingRegion;

    my $legend_x = 12;
    my $legend_y = $height - $line_h - 7;
    $dc->SetTextForeground($white);
    $dc->SetPen(pen($sea, 1));
    for my $k (0 .. $#levels) {
        $dc->SetBrush(brush(colour(@{$ink[$k]})));
        $dc->DrawCircle($legend_x, $legend_y + int($line_h / 2), 5);
        $dc->DrawText($levels[$k], $legend_x + 10, $legend_y);
        my ($tw) = $dc->GetTextExtent($levels[$k]);
        $legend_x += $tw + 30;
    }
    return [$v, $left, $top, $selected, $z];
}

my $smoke_result = 1;
sub make_window {
    my $frame = Wx::Frame->new(undef, -1, 'Storm Track   |   Cedar   -   Simulated observations',
                                [-1, -1], [1080, 650]);
    my $panel = Wx::Panel->new($frame, -1);
    my $root = Wx::BoxSizer->new(Wx::wxVERTICAL());
    my $toolbar = Wx::BoxSizer->new(Wx::wxHORIZONTAL());
    my $body = Wx::BoxSizer->new(Wx::wxHORIZONTAL());
    my $prev = Wx::Button->new($panel, -1, '&Previous');
    my $play = Wx::Button->new($panel, -1, '&Play');
    my $next = Wx::Button->new($panel, -1, '&Next');
    my $scale = Wx::Choice->new($panel, -1, [-1, -1], [-1, -1],
                              ['Fit track', '150%', '250%', '400%']);
    $scale->SetSelection(0);
    $scale->SetToolTip('Magnify the chart around the selected observation.');
    $toolbar->Add($_, 0, Wx::wxRIGHT() | Wx::wxALIGN_CENTER_VERTICAL(), 6)
        for ($prev, $play, $next);
    $toolbar->AddStretchSpacer(1);
    $toolbar->Add(Wx::StaticText->new($panel, -1, 'Zoom'), 0,
                  Wx::wxRIGHT() | Wx::wxALIGN_CENTER_VERTICAL(), 8);
    $toolbar->Add($scale, 0, Wx::wxALIGN_CENTER_VERTICAL());
    my $readout = Wx::StaticText->new($panel, -1, description(11));
    my $canvas = Wx::Panel->new($panel, -1);
    $canvas->SetMinSize([380, 270]);
    $canvas->SetToolTip('Click a point to see the corresponding advisory.');
    my $table = Wx::ListCtrl->new($panel, -1, [-1, -1], [-1, -1],
                                   Wx::wxLC_REPORT() | Wx::wxLC_SINGLE_SEL());
    my @headers = ('No.', 'Time (UTC)', 'Wind (kt)', 'hPa');
    $table->InsertColumn($_, $headers[$_]) for 0 .. $#headers;
    for my $i (0 .. $#track) {
        $table->InsertStringItem($i, sprintf('%02d', $i + 1));
        $table->SetItem($i, 1, stamp($i));
        $table->SetItem($i, 2, "$track[$i][2]");
        $table->SetItem($i, 3, "$track[$i][3]");
    }
    my $tw = 36;
    my @samples = ('No.  ', '00 Sep 00Z   ', 'Wind (kt)  ', '1009  ');
    for my $col (0 .. $#headers) {
        my ($cw) = $table->GetTextExtent($samples[$col]);
        $table->SetColumnWidth($col, $cw + 14);
        $tw += $cw + 14;
    }
    $table->SetMinSize([$tw, 200]);
    $body->Add($canvas, 1, Wx::wxEXPAND() | Wx::wxRIGHT(), 10);
    $body->Add($table, 0, Wx::wxEXPAND());
    $root->Add($toolbar, 0, Wx::wxEXPAND() | Wx::wxALL(), 10);
    $root->Add($readout, 0, Wx::wxLEFT() | Wx::wxRIGHT(), 10);
    $root->Add($body, 1, Wx::wxEXPAND() | Wx::wxALL(), 10);
    $panel->SetSizer($root);
    $frame->CreateStatusBar;
    $frame->SetStatusText('Fictional data. Select a point or row, or press Play to replay all 18 advisories.');
    $frame->SetMinSize([$tw + 445, 480]);

    my ($i, $z, $playing) = (-1, 0, 0);
    my ($chart, $error);
    my $timer = Wx::Timer->new($frame, 4201);
    my $stop = sub {
        $timer->Stop;
        $playing = 0;
        $play->SetLabel('&Play');
    };
    my $select = sub {
        my ($row) = @_;
        return if $row < 0 || $row > $#track || $row == $i;
        $i = $row;
        my $mask = Wx::wxLIST_STATE_SELECTED() | Wx::wxLIST_STATE_FOCUSED();
        $table->SetItemState($i, $mask, $mask);
        $table->EnsureVisible($i);
        $readout->SetLabel(description($i));
        $prev->Enable($i > 0 ? 1 : 0);
        $next->Enable($i < $#track ? 1 : 0);
        $stop->() if $i == $#track;
        $canvas->Refresh(0);
    };
    Wx::Event::EVT_PAINT($canvas, sub {
        eval { $chart = paint_track($canvas, $i, $z); 1 } or do {
            $error = $@ || 'Chart could not be drawn';
            $frame->SetStatusText($error);
        };
    });
    Wx::Event::EVT_SIZE($canvas, sub { $canvas->Refresh(0); $_[1]->Skip });
    Wx::Event::EVT_LEFT_DOWN($canvas, sub {
        return unless $chart;
        my ($v, $left, $top) = @$chart;
        my $row = nearest($v, $_[1]->GetX - $left, $_[1]->GetY - $top, 12);
        if (defined $row) { $stop->(); $select->($row) }
    });
    Wx::Event::EVT_LIST_ITEM_SELECTED($frame, $table->GetId, sub {
        my $row = $_[1]->GetIndex;
        return if $row == $i;
        $stop->();
        $select->($row);
    });
    Wx::Event::EVT_CHOICE($frame, $scale->GetId, sub {
        $z = $scale->GetSelection;
        $canvas->Refresh(0);
    });
    Wx::Event::EVT_BUTTON($frame, $prev->GetId, sub { $stop->(); $select->($i - 1) });
    Wx::Event::EVT_BUTTON($frame, $next->GetId, sub { $stop->(); $select->($i + 1) });
    Wx::Event::EVT_BUTTON($frame, $play->GetId, sub {
        if ($playing) { $stop->(); return }
        $select->(0) if $i == $#track;
        $playing = 1;
        $play->SetLabel('&Pause');
        $timer->Start(750);
    });
    Wx::Event::EVT_TIMER($frame, 4201, sub { $select->($i + 1) if $playing });

    my $watch;
    if ($smoke) {
        $watch = Wx::Timer->new($frame, 4202);
        my $ticks = 0;
        Wx::Event::EVT_TIMER($frame, 4202, sub {
            ++$ticks;
            if (!$error && $ticks < 50) {
                return unless $chart && $chart->[3] == $i && $chart->[4] == $z;
                if ($i == 0) {
                    my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $next->GetId);
                    $event->SetEventObject($next);
                    $next->GetEventHandler->ProcessEvent($event);
                    return;
                }
                return unless $i == 1 && $readout->GetLabel eq description(1)
                    && $table->GetItemState(1, Wx::wxLIST_STATE_SELECTED());
                $smoke_result = 0;
                print "Storm Track GUI smoke test passed\n";
            } else {
                warn ($error || "Storm Track GUI smoke test timed out\n");
            }
            $watch->Stop;
            $frame->Close(1);
        });
        $watch->Start(100);
    }
    Wx::Event::EVT_CLOSE($frame, sub {
        $timer->Stop;
        $watch->Stop if $watch;
        $_[1]->Skip;
    });
    $select->(0);
    $frame->Centre;
    $frame->Show(1);
    return $frame;
}

{
    package StormTrack::App;
    our @ISA = ('Wx::App');
    sub OnInit {
        my ($self) = @_;
        $self->SetTopWindow(main::make_window());
        return 1;
    }
}
my $app = StormTrack::App->new;
$app->MainLoop;
exit($smoke ? $smoke_result : 0);
