use strict;
use warnings;
use File::Spec;
use File::Find;
use JSON::PP qw(encode_json);
use Perl::PrereqScanner ();
# QA helper for the deliberately plugin-discovered upstream source tree.
# Explicitly include actual files available in the active Perl, while
# leaving local plugin sources to the Resources setting.
my ($root) = @ARGV;
die "Usage: perl qa/demo-module-options.pl UPSTREAM_ROOT\n" unless $root && -d $root;
my $lib = File::Spec->catdir($root,'lib');
my $scanner = Perl::PrereqScanner->new;
my %modules;
File::Find::find({no_chdir=>1,wanted=>sub {
    return unless -f $_ && /[.]pm\z/;
    my $req=$scanner->scan_file($_)->as_string_hash;
    $modules{$_}=1 for keys %$req;
}}, $lib);
# Both are known PAR runtime omissions on configurations that use them.
$modules{UNIVERSAL}=1;
$modules{deprecate}=1;
my @forced;
for my $module (sort keys %modules) {
    next unless $module =~ /\A[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*\z/a && $module ne 'perl';
    my @parts=split /::/,$module;
    $parts[-1].='.pm';
    next if -f File::Spec->catfile($lib,@parts);
    next unless grep { !ref && -f File::Spec->catfile($_,@parts) } @INC;
    # The actual selected-Perl dependency probe checks whether each file loads.
    push @forced,$module;
}
print encode_json(\@forced),"\n";
