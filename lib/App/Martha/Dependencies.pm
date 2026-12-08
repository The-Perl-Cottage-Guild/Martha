package App::Martha::Dependencies;

use strict;
use warnings;
use CPAN::Meta ();
use CPAN::Meta::Requirements ();
use File::Find ();
use File::Spec;
use Perl::PrereqScanner ();

sub requirements {
    my ($root, $entry) = @_;
    my $requirements = CPAN::Meta::Requirements->new;
    my @files = ($entry);
    my $lib = File::Spec->catdir($root, 'lib');
    if (-d $lib) {
        File::Find::find({ no_chdir => 1, wanted => sub {
            push @files, $File::Find::name if -f $_ && !-l $_ && /\.pm\z/i;
        } }, $lib);
    }

    for my $name (qw(META.json META.yml)) {
        my $path = File::Spec->catfile($root, $name);
        next unless -f $path;
        my $metadata = CPAN::Meta->load_file($path);
        $requirements->add_requirements($metadata->effective_prereqs->requirements_for('runtime', 'requires'));
        last;
    }
    my $scanner = Perl::PrereqScanner->new;
    for my $file (@files) {
        $requirements->add_requirements($scanner->scan_file($file));
    }

    my $modules = $requirements->as_string_hash;
    for my $module (keys %$modules) {
        next unless $module =~ /\A[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*\z/a;
        my @parts = split /::/, $module;
        $parts[-1] .= '.pm';
        delete $modules->{$module} if -f File::Spec->catfile($lib, @parts)
            || -f File::Spec->catfile($root, @parts);
    }
    if (grep { /\APDL(?:::|\z)/ } keys %$modules) {
        $modules->{PDL} //= '0';
    }
    return $modules;
}

# Run by the selected Perl. Keep this probe limited to Perl core modules so
# a second Strawberry installation need not have Martha installed in it.
sub probe_source {
    return <<'PROBE';
use strict;
use warnings;
use CPAN::Meta::Requirements;
use JSON::PP;
my ($input, $output) = @ARGV;
open my $in, '<:raw', $input or die $!;
my $modules = decode_json(do { local $/; <$in> });
close $in;
my $constraints = CPAN::Meta::Requirements->from_string_hash($modules);
my @checks;
my $pdl_ok = 1;
for my $module (sort { ($b eq 'PDL') <=> ($a eq 'PDL') || $a cmp $b } keys %$modules) {
    my %check = (module => $module, required => $modules->{$module}, state => 'Ready');
    if ($module eq 'perl') {
        $check{version} = "$]";
    } elsif (!$pdl_ok && $module =~ /^PDL::/) {
        $check{state} = 'Needs working PDL';
    } elsif ($module =~ /\A[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*\z/a) {
        (my $path = "$module.pm") =~ s{::}{/}g;
        my $loaded = eval { require $path; 1 };
        # wxPerl defines these classes in Wx.pm rather than in separate .pm files.
        $loaded ||= $INC{'Wx.pm'} && $module =~ /\AWx::(?:App|Frame|Dialog|Panel)\z/
            && $module->can('new');
        if (!$loaded) {
            $check{state} = $@ =~ /\ACan't locate \Q$path\E in \@INC/ ? 'Missing' : 'Load failed';
            $check{detail} = "$@";
        } else {
            $check{version} = eval { '' . $module->VERSION } || '0';
            if ($module eq 'PDL' && !eval { PDL->import; main::pdl(1, 2, 3)->sum == 6 }) {
                $check{state} = 'Load failed';
                $check{detail} = $@ || 'PDL calculation returned an unexpected result';
            }
        }
    } else {
        next;
    }
    if ($check{state} eq 'Ready' && !eval { $constraints->accepts_module($module, $check{version}) }) {
        $check{state} = 'Version too old or incompatible';
    }
    $pdl_ok = $check{state} eq 'Ready' if $module eq 'PDL';
    push @checks, \%check;
}
open my $out, '>:raw', $output or die $!;
print {$out} encode_json(\@checks) or die $!;
close $out or die $!;
PROBE
}

1;
