package App::Martha::ProcessOutput;
use strict;
use warnings;
use File::Temp ();

# Keep quoted paths and command arguments out of cmd.exe (including the
# standard Program Files (x86) installer path). Forward both output streams.
sub run {
    my ($emit,$program,@args)=@_;
    die "Missing executable\n" unless defined($program) && -f $program;
    my $wrapper=File::Temp->new(TEMPLATE=>'martha-command-XXXXXX',SUFFIX=>'.pl',TMPDIR=>1);
    print {$wrapper} <<'PERL' or die "Could not write process launcher: $!\n";
use strict;
use warnings;
open STDERR,'>&',\*STDOUT or die "Could not capture errors: $!\n";
my $program=shift @ARGV;
system {$program} $program,@ARGV;
my $status=$?;
if ($status == -1) {
    warn "Could not start $program: $!\n";
    exit 127;
}
exit($status & 127 ? 128+($status & 127) : $status >> 8);
PERL
    close $wrapper or die "Could not close process launcher: $!\n";
    open my $pipe, '-|', $^X,"$wrapper",$program,@args or die "Could not launch $program: $!\n";
    $emit->($_) while <$pipe>;
    close $pipe;
    my $status=$?;
    return $status == -1 ? 127 : $status & 127 ? 128+($status & 127) : $status >> 8;
}
1;
