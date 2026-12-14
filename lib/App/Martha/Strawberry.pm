package App::Martha::Strawberry;

use strict;
use warnings;
use App::Martha::Profiles ();
use File::Basename qw(dirname);
use File::Spec;

sub layout {
    my ($executable) = @_;
    return unless defined $executable && -f $executable;
    my $perl = App::Martha::Profiles::canonical_path($executable) or return;
    return unless $perl =~ m{[\\/]perl[\\/]bin[\\/]perl\.exe\z}i;
    my $root = dirname(dirname(dirname($perl)));
    my @bins = map { File::Spec->catdir($root, split m{/}, $_) }
        qw(perl/site/bin perl/bin c/bin);
    my $find = sub {
        my ($name, @dirs) = @_;
        for my $dir (@dirs) {
            my $path = File::Spec->catfile($dir, $name);
            return $path if -f $path;
        }
        return undef;
    };
    my %tools = (perl => $perl);
    for my $name (qw(gcc gmake objdump)) {
        $tools{$name} = $find->("$name.exe", $bins[2]);
    }
    for my $name (qw(pp pp_autolink wxpar cpanm pvim kephra)) {
        $tools{$name} = $find->($name, @bins[0, 1]) // $find->("$name.pl", @bins[0, 1]);
    }
    my $activation = $find->('portableshell.bat', $root);
    return {
        perl => $perl, root => $root, toolchainBin => $bins[2],
        dllSearchDirs => \@bins, tools => \%tools,
        activation => $activation,
        standalone => 1,
    };
}

sub probe_source {
    return <<'PERL';
use strict;
use warnings;
use Config;
use DynaLoader ();
use JSON::PP ();
my %result = (perl => $^X, perlVersion => sprintf('%vd', $^V),
              architecture => $Config{archname});
if (eval { require Wx; require Alien::wxWidgets; 1 }) {
    $result{wxVersion} = "" . Wx->VERSION;
    $result{alienVersion} = "" . Alien::wxWidgets->VERSION;
    {
        no warnings 'once';
        $result{wxWidgetsVersion} = "$Wx::wxVERSION";
    }
    $result{wxXs} = (grep { m{[\\/]Wx(?:\.xs)?\.dll\z}i } @DynaLoader::dl_shared_objects)[0];
    $result{wxPm} = $INC{'Wx.pm'};
    $result{alienPm} = $INC{'Alien/wxWidgets.pm'};
    $result{alienPrefix} = eval { Alien::wxWidgets->prefix };
} else {
    $result{wxError} = "$@";
}
if (eval { require PDL; PDL->import; main::pdl(1, 2, 3)->sum == 6 }) {
    $result{pdlVersion} = "$PDL::VERSION";
} else {
    $result{pdlError} = "$@" unless $@ =~ /\ACan't locate PDL\.pm in \@INC/;
}
print JSON::PP::encode_json(\%result), "\n";
PERL
}

1;
