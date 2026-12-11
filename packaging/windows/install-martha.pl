use strict;
use warnings;
use File::Spec;
use Cwd qw(abs_path);

$| = 1;
my ($root, $archive, $version) = @ARGV;
sub canonical {
    my $absolute = abs_path(shift) // return '';
    $absolute =~ tr{\\}{/};
    return lc $absolute;
}
my $expected = File::Spec->catfile($root, qw(perl bin perl.exe));
die "Selected Perl does not match $^X\n" unless canonical($expected) eq canonical($^X);
print "Selected Perl: $^X ($^V)\n";
require Wx;
print "wxPerl: $Wx::VERSION\n";
my ($cpanm) = grep { -f } map { File::Spec->catfile($root, 'perl', @$_, 'cpanm') }
    ['bin'], ['site','bin'];
die "Could not find cpanm in $root\n" unless defined $cpanm;
print "Installing $archive using $cpanm\n";
system {$^X} $^X, $cpanm, '--verbose', '--reinstall', $archive;
die "cpanm failed (status $?)\n" if $?;
require App::Martha;
die "App::Martha version $App::Martha::VERSION differs from $version\n"
    unless $App::Martha::VERSION eq $version;
my $module = canonical($INC{'App/Martha.pm'});
my $site = canonical(File::Spec->catdir($root, qw(perl site lib)));
die "Martha was loaded outside the selected site library: $module\n"
    unless $site && index($module,"$site/") == 0;
die "Installed martha script is missing\n" unless -f File::Spec->catfile($root,qw(perl site bin martha));
print "Verified App::Martha $version at $module\n";
