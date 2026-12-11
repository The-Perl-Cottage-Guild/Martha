package App::Martha::WxRuntime;

use strict;
use warnings;
use File::Basename qw(basename dirname);
use File::Find qw(find);
use File::Spec;

sub resolve {
    my ($env, $toolchain, $inside) = @_;
    my $wx = $env ? ($env->{nativeModules} || {})->{Wx} || {} : {};
    my $valid = sub { defined($_[0]) && -f $_[0] && (!$env || $inside->($env->{root}, $_[0])) };
    my @dirs = ($toolchain, $env ? @{$env->{dllSearchDirs} || []} : ());
    if ($env) {
        push @dirs, map { File::Spec->catdir($env->{root}, split m{/}, $_) } qw(c/bin perl/site/bin perl/bin);
    }
    my (%by_name, %dir_seen);
    # Prefer DLL locations identified by the loader over a directory search.
    for my $data (@{$wx->{toolkitRuntimeFiles} || []}, @{$wx->{runtimeFiles} || []}) {
        next unless ref($data) eq 'HASH' && $valid->($data->{path});
        $by_name{lc basename($data->{path})} //= $data->{path};
    }
    my $binding = $wx->{xsPath} // $by_name{'wx.xs.dll'};
    if ($env && !$valid->($binding)) {
        $binding = File::Spec->catfile($env->{root}, qw(perl site lib auto Wx Wx.xs.dll));
    }
    unshift @dirs, dirname($binding) if $valid->($binding);
    for my $dir (grep { defined($_) && length($_) && !$dir_seen{lc $_}++ } @dirs) {
        next if $env && !$inside->($env->{root}, $dir);
        opendir my $dh, $dir or next;
        for my $name (grep { /^(?:lib)?wx(?:base|msw).+\.dll\z/i } readdir $dh) {
            my $path = File::Spec->catfile($dir, $name);
            $by_name{lc $name} //= $path if $valid->($path);
        }
        closedir $dh;
    }

    my @files = $valid->($binding) ? ($binding) : ();
    return ([], ['Wx.xs.dll']) if $env && $env->{standalone} && !@files;
    my $objdump = $env && ref($env->{tools}) eq 'HASH' ? $env->{tools}{objdump} : undef;
    my @imports = @files && $valid->($objdump) ? _wx_imports($objdump, $binding) : ();
    if ($env && (!@imports || grep { !exists $by_name{$_} } @imports)) {
        # Alien can keep its DLLs in a private toolkit tree outside PATH.
        for my $lib (qw(site vendor)) {
            my $alien = File::Spec->catdir($env->{root}, 'perl', $lib, qw(lib Alien wxWidgets));
            next unless -d $alien && $inside->($env->{root}, $alien);
            find({ no_chdir => 1, wanted => sub {
                my $path = $File::Find::name;
                my $name = lc basename($path);
                return unless $name =~ /^(?:lib)?wx(?:base|msw).+\.dll\z/ && $valid->($path);
                $by_name{$name} //= $path;
            } }, $alien);
        }
    }
    if ((grep { /^(?:lib)?wxmsw\d+u_core_/ } @imports) &&
        (grep { /^(?:lib)?wxbase\d+u_/ } @imports)) {
        my @missing = grep { !exists $by_name{$_} } @imports;
        push @files, map { $by_name{$_} } grep { exists $by_name{$_} } @imports;
        return (\@files, \@missing);
    }

    my %base = map { /^(?:lib)?wxbase(\d+)u_[^.]+\.dll\z/ ? ($1 => $_) : () } sort keys %by_name;
    my %core = map { /^(?:lib)?wxmsw(\d+)u_core_[^.]+\.dll\z/ ? ($1 => $_) : () } sort keys %by_name;
    my @pairs = grep { exists $core{$_} } keys %base;
    my $version = $env && ref($env->{observation}) eq 'HASH' ? $env->{observation}{wxWidgetsVersion} : '';
    $version //= '';
    $version =~ s/\.//g;
    my @matching = grep { $_ eq $version } @pairs;
    # With ambiguous legacy metadata, avoid pairing the binding with an arbitrary toolkit.
    my $selected = $version ne '' ? $matching[0] : @pairs == 1 ? $pairs[0] : undef;
    return (\@files, $env ? ['matching base and core'] : []) unless defined $selected;
    push @files, @by_name{$base{$selected}, $core{$selected}};
    push @files, map { $by_name{$_} } sort grep { /^(?:lib)?wxmsw\Q$selected\Eu_stc_[^.]+\.dll\z/ } keys %by_name;
    return (\@files, []);
}

sub _wx_imports {
    my ($objdump, $binding) = @_;
    open my $pipe, '-|', $objdump, '-p', $binding or return;
    my %imports;
    while (my $line = <$pipe>) {
        $imports{lc $1} = 1 if $line =~ /DLL Name:\s*((?:lib)?wx(?:base|msw)\S+\.dll)/i;
    }
    close $pipe or return;
    return sort keys %imports;
}

1;
