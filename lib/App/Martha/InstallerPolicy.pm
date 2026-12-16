package App::Martha::InstallerPolicy;
use strict;
use warnings;
sub default_flag { !defined($_[0]) || $_[0] ? 1 : 0 }
sub artwork_path { defined($_[0]) && !ref($_[0]) && $_[0] ne '0' ? $_[0] : '' }
sub launch_flags {
    my ($offer,$checked) = @_;
    return '' unless $offer;
    return 'nowait postinstall skipifsilent' . ($checked ? '' : ' unchecked');
}
sub launch_settings {
    my ($text,$exe) = @_;
    my $in_run = 0;
    for my $line (split /\r?\n/, $text) {
        if ($line =~ /^\s*\[([^\]]+)\]/) { $in_run = lc($1) eq 'run'; next }
        next unless $in_run && $line =~ /^\s*Filename:\s*"([^"]+)"/i;
        my $path = $1;
        next unless lc($path) eq lc('{app}\\{#MyAppExe}') ||
            length($exe // '') && lc($path) eq lc('{app}\\' . $exe);
        my ($flags) = $line =~ /(?:^|;)\s*Flags:\s*([^;]+)/i;
        my %flags = map { lc($_)=>1 } split /\s+/, ($flags // '');
        next unless $flags{postinstall};
        return (1, $flags{unchecked} ? 0 : 1);
    }
    return (0,1);
}
sub setup_result {
    my ($exit) = @_;
    return 'Setup completed; application functionality not tested.' if defined($exit) && $exit == 0;
    return 'Setup canceled before installation.' if defined($exit) && $exit == 2;
    return 'Setup interrupted during installation.' if defined($exit) && $exit == 5;
    return 'Setup failed (exit ' . ($exit // 'unknown') . '). See Output.';
}
1;
