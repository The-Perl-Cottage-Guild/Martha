package App::Martha::LocalGraph;
use strict;
use warnings;
use Cwd qw(abs_path);
use File::Spec;
use File::Basename qw(dirname);
use CPAN::Meta::Requirements ();
use App::Martha::FileOps ();
sub resolve_module {
    my ($module,@dirs)=@_;
    return unless $module =~ /\A[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*\z/a;
    my @parts=split /::/,$module; $parts[-1].='.pm';
    for my $dir (@dirs) {
        my $file=File::Spec->catfile($dir,@parts);
        next unless -f $file && !-l $file;
        my $real=abs_path($file); my $base=abs_path($dir);
        next unless $real && $base;
        my $relative=File::Spec->abs2rel($real,$base);
        next if File::Spec->file_name_is_absolute($relative) || grep {$_ eq '..'} File::Spec->splitdir($relative);
        return $real;
    }
    return;
}
sub collect {
    my (%arg)=@_;
    my $requirements=CPAN::Meta::Requirements->new;
    my (%origins,%visited,%locals,@notes);
    my @queue=($arg{entry});
    my $add=sub {
        my ($req,$method,$parent)=@_;
        $requirements->add_requirements($req);
        for my $module (sort keys %{$req->as_string_hash}) {
            push @{$origins{$module}},{method=>$method,required_by=>$parent};
            my $path=resolve_module($module,@{$arg{dirs}});
            if ($path) { $locals{$module}=$path; push @queue,$path }
        }
    };
    $add->($_->[0],$_->[1],$_->[2]) for @{$arg{declared}//[]};
    while (@queue) {
        my $file=shift @queue;
        my $canonical=abs_path($file)//die "Missing Perl source: $file\n";
        my $key=$^O eq 'MSWin32'?lc($canonical):$canonical;
        next if $visited{$key}++;
        die "Local Perl dependency graph exceeds 4096 files\n" if keys(%visited)>4096;
        my $text=App::Martha::FileOps::read_bytes($file);
        push @notes,"Dynamic require in $file: review forced modules or runtime evidence."
            if $text =~ /\brequire\s+(?:\$|\()/;
        $add->($arg{scan}->($file),'Perl source scan',$file);
    }
    my $modules=$requirements->as_string_hash;
    my @rows;
    for my $module (sort keys %locals) {
        my $path=$locals{$module};
        my $constraint=delete $modules->{$module};
        my $text=App::Martha::FileOps::read_bytes($path);
        # Only literal version assignments: do not execute a local module for inspection.
        my ($version)=$text =~ /\b\$VERSION\s*=\s*['"]?(v?[0-9][0-9._]*)(?=['";\s])/;
        my $state='Included in project';
        if ($constraint ne '0') {
            $state='Local version not verified' unless defined($version) && eval {$requirements->accepts_module($module,$version)};
        }
        push @rows,{module=>$module,required=>$constraint,state=>$state,detail=>$path,path=>$path,
            version=>$version,resolution=>'Project file (static inspection)'};
    }
    return ($modules,\@rows,\%origins,\@notes);
}
1;
