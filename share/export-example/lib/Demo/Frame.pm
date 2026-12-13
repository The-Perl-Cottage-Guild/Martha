# Representative generated wxPerl layout.
package Demo::Frame;
use strict;
use warnings;
use Wx qw(wxBITMAP_TYPE_PNG wxVERTICAL wxALL);
use Wx::Event qw(EVT_BUTTON);
use parent -norequire, 'Wx::Frame';
use Demo::Handlers ();

sub new {
    my ($class, $image) = @_;
    my $frame = $class->SUPER::new(undef, -1, 'Export demo 1.0.0');
    my $bitmap = Wx::Bitmap->new($image, wxBITMAP_TYPE_PNG);
    die "Could not load $image\n" unless $bitmap->IsOk;
    my $panel = Wx::Panel->new($frame);
    my $layout = Wx::BoxSizer->new(wxVERTICAL);
    $layout->Add(Wx::StaticBitmap->new($panel, -1, $bitmap), 0, wxALL, 8);
    $frame->{button} = Wx::Button->new($panel, -1, 'Click me');
    $frame->{status} = Wx::StaticText->new($panel, -1, 'Ready');
    $layout->Add($_, 0, wxALL, 8) for @{$frame}{qw(button status)};
    $panel->SetSizer($layout);
    $layout->Fit($frame);
    EVT_BUTTON($frame, $frame->{button}->GetId, \&Demo::Handlers::on_click);
    return $frame;
}

1;
