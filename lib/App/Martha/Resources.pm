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

1;
