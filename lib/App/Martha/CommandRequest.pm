package App::Martha::CommandRequest;
use strict;
use warnings;
use Cwd qw(abs_path);
use File::Basename qw(dirname basename);
use File::Spec;
use Getopt::Long ();
sub usage {
    return <<'HELP';
Usage: martha build SCRIPT | DIRECTORY | PROJECT.wxp [options]
       martha plan SCRIPT | DIRECTORY | PROJECT.wxp [options]
Options: --entry RELATIVE_SCRIPT --target exe|installer --app-version VERSION
         --icon FILE --welcome-image FILE --header-image FILE --zip --verbose
         --force-module MODULE (repeatable) --rebuild
Build uses the Windows desktop packaging engine without interactive decisions.
Plan selects inputs without writing anything. Build never runs or installs the output.
Only package source you trust. Open the .wxp in Martha for interactive review.
HELP
}
sub entries {
    my ($root)=@_;
    my @entries;
    for my $subdir ('','bin','script') {
        my $folder=File::Spec->catdir($root,$subdir);
        next unless -d $folder;
        opendir my $dir,$folder or die "Cannot list $folder: $!\n";
        for (sort readdir $dir) {
            next if /^\./ || !( /[.]pl\z/i || ($subdir && /\A[^.]+\z/) );
            my $p=File::Spec->catfile($folder,$_);
            push @entries,$p if -f $p && !-l $p;
        }
        closedir $dir;
    }
    return @entries;
}
sub inside {
    my ($root,$path)=@_;
    my $rel=File::Spec->abs2rel($path,$root);
    return !File::Spec->file_name_is_absolute($rel) && !grep {$_ eq '..'} File::Spec->splitdir($rel);
}
sub parse {
    my (@args)=@_;
    my %opt=(target=>'installer');
    my @force;
    my $parser=Getopt::Long::Parser->new(config=>[qw(no_auto_abbrev no_ignore_case)]);
    $parser->getoptionsfromarray(\@args, 'entry=s'=>\$opt{entry},'target=s'=>\$opt{target},
        'app-version=s'=>\$opt{version},'icon=s'=>\$opt{icon},
        'welcome-image=s'=>\$opt{welcome},'header-image=s'=>\$opt{header},
        'force-module=s@'=>\@force,'zip'=>\$opt{zip},'rebuild'=>\$opt{rebuild},'verbose'=>\$opt{verbose})
        or die usage();
    die usage() unless @args==1 && $opt{target}=~/\A(?:exe|installer)\z/;
    die "Use a numeric dotted application version.\n" if defined($opt{version}) && $opt{version}!~/\A[0-9]+(?:[.][0-9]+)*\z/;
    die "Invalid Perl module name.\n" if grep {!/\A[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*\z/a} @force;
    $opt{force_modules}=\@force;
    for my $key (qw(icon welcome header)) {
        next unless defined $opt{$key};
        my $file=abs_path($opt{$key});
        die "Artwork missing: $opt{$key}\n" unless defined($file) && -f $file;
        $opt{$key}=$file;
    }
    my $input=abs_path($args[0]) or die "Input does not exist: $args[0]\n";
    my ($root,$entry,$project);
    if (-d $input) {
        $root=$input;
        opendir my $dh,$root or die "Cannot list $root: $!\n";
        my @projects=sort grep {/[.]wxp\z/i && -f File::Spec->catfile($root,$_)} readdir $dh;
        closedir $dh;
        die "Multiple projects. Specify a .wxp file or --entry.\n" if @projects>1 && !defined $opt{entry};
        $project=File::Spec->catfile($root,$projects[0]) if @projects==1 && !defined $opt{entry};
        if (defined $opt{entry}) {
            die "Use a relative --entry inside the directory.\n" if File::Spec->file_name_is_absolute($opt{entry});
            $entry=abs_path(File::Spec->catfile($root,$opt{entry}));
            die "Entry is missing or outside the project.\n" unless $entry && -f $entry && inside($root,$entry);
        } elsif (!$project) {
            my @entries=entries($root);
            die "No entry script found. Use --entry.\n" unless @entries;
            die "Multiple entry scripts. Use --entry with one of:\n".join("\n",@entries)."\n" if @entries>1;
            $entry=$entries[0];
        }
    } elsif (-f $input && $input =~ /[.]wxp\z/i) {
        die "--entry is for directory input.\n" if defined $opt{entry};
        $project=$input;
        $root=dirname($input);
    } elsif (-f $input) {
        die "--entry is for directory input.\n" if defined $opt{entry};
        $entry=$input;
        $root=dirname($entry);
        $root=dirname($root) if basename($root)=~/\A(?:bin|script)\z/i && -d File::Spec->catdir(dirname($root),'lib');
    } else { die "Select a regular script, directory or project.\n" }
    if ($entry) {
        my $name=basename($entry); $name=~s/[.](?:pl|pm)\z//i;
        $project=File::Spec->catfile($root,"$name.wxp");
    }
    return {%opt,root=>$root,entry=>$entry,project=>$project};
}
1;
