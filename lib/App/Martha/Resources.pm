package App::Martha::Resources;

use strict;
use warnings;
use Cwd qw(abs_path);
use File::Spec;

sub project_relative_path {
    my ($root, $path) = @_;
    my $base = abs_path($root);
    my $target = (-f $path || -d $path) ? abs_path($path) : undef;
    die "Resource is missing: $path\n" unless $target;
    die "Choose an existing project folder first.\n" unless $base && -d $base;

    my $relative = File::Spec->abs2rel($target, $base);
    $relative =~ tr{\\}{/};
    die "Choose a file or subfolder inside the project: $path\n"
        if $relative eq '.' || File::Spec->file_name_is_absolute($relative)
        || $relative =~ m{(?:\A|/)\.\.(?:/|\z)};
    die "Resource paths cannot contain semicolons or line breaks: $path\n"
        if $relative =~ /[;\r\n]/;
    return $relative;
}

sub packaging_paths {
    my ($root, @paths) = @_;
    my %files;
    for my $relative (@paths) {
        die "Invalid project resource path: $relative\n"
            if $relative =~ m{(?:\A|/)(?:\.|\.\.|)(?:/|\z)|[:\\;\r\n]};
        next if $relative =~ m{\Ashare(?:/|\z)}i;
        my $source = File::Spec->catfile($root, split m{/}, $relative);
        project_relative_path($root, $source);
        $files{lc $relative} //= [$source, $relative];
    }

    # An explicitly included folder already contributes all of its descendants.
    return map { $files{$_} } grep {
        my $parent = $_;
        my $included = 0;
        while ($parent =~ s{/[^/]+\z}{}) {
            if (exists $files{$parent}) {
                $included = 1;
                last;
            }
        }
        !$included;
    } sort keys %files;
}

# Conservative static local closure: all lib PMs and direct/transitive literal
# use/require references to adjacent modules. Dynamic loads still need scanner
# evidence, forced includes or runtime tests; this is not a full Perl parser.
sub packaging_manifest {
    my ($project, $root, $entry, @extra) = @_;
    my $cache = ref($extra[-1]) eq 'HASH' ? pop @extra : undef;
    require File::Find;
    require File::Basename;
    require App::Martha::InputKeys;
    my %files;
    my $base = abs_path($project) // die "Project root missing: $project\n";
    my $add = sub {
        my ($file) = @_;
        my $relative = project_relative_path($base, $file);
        $files{$relative} = abs_path($file);
    };
    my @source = ($entry);
    if ($root) {
        my $lib = File::Spec->catdir($root, 'lib');
        if (-d $lib) {
            File::Find::find({ no_chdir => 1, wanted => sub {
                push @source, $_ if -f $_ && /[.]pm\z/i;
            } }, $lib);
        }
        my %seen;
        while (@source) {
            my $file = shift @source;
            next if $seen{abs_path($file) // $file}++;
            $add->($file);
            my $text = App::Martha::FileOps::read_bytes($file);
            while ($text =~ /(?:^|[;\n])\s*(?:use|require)\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)*)\b/gm) {
                my @parts = split /::/, $1;
                $parts[-1] .= '.pm';
                for my $dir (File::Basename::dirname($file), $lib, $root, File::Basename::dirname($entry)) {
                    my $candidate = File::Spec->catfile($dir, @parts);
                    if (-f $candidate) { push @source, $candidate; last; }
                }
            }
        }
        for my $name (qw(META.json META.yml cpanfile)) {
            my $path = File::Spec->catfile($root,$name);
            $add->($path) if -f $path;
        }
        my $share = File::Spec->catdir($root, 'share');
        my @paths = (-d $share ? ([$share, 'share']) : (), packaging_paths($project, @extra));
        for my $resource (@paths) {
            my ($path) = @$resource;
            if (-d $path) {
                File::Find::find({ no_chdir => 1, wanted => sub { $add->($_) if -f $_ } }, $path);
            } else {
                $add->($path);
            }
        }
    }
    return [map { +{ path=>$_, sha256=>$cache ? App::Martha::InputKeys::display_hash($cache,$files{$_})
        : App::Martha::InputKeys::file_hash($files{$_}) } } sort keys %files];
}
sub packaging_digest {
    require App::Martha::InputKeys;
    return App::Martha::InputKeys::key(packaging_manifest(@_));
}
1;
