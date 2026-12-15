package App::Martha::NativeGraph;
use strict;
use warnings;
use File::Spec;
use File::Basename qw(dirname basename);
use Cwd qw(abs_path);
sub walk {
    my (%arg)=@_;
    my @queue=@{$arg{roots}};
    my (%seen,%selected,@edges,@warnings,@blocked);
    my $canonical=sub { my $p=abs_path($_[0])//$_[0]; $p =~ tr{\\}{/}; $^O eq 'MSWin32'?lc($p):$p };
    my %by_name;
    for my $path (@queue) { push @{$by_name{lc basename($path)}},$path }
    while (@queue) {
        my $path=shift @queue;
        next if $seen{$canonical->($path)}++;
        if (keys(%seen)>($arg{limit}//256)) {push @warnings,'Native graph traversal limit reached; coverage incomplete';last}
        my $info=eval {$arg{inspect}->($path)};
        unless ($info && ref($info->{imports}) eq 'ARRAY') {
            push @warnings,"Could not inspect $path: ".($@||'no import table'); next;
        }
        if ($arg{architecture} && $info->{architecture} && $arg{architecture} ne $info->{architecture}) {
            push @blocked,"Architecture mismatch: $path ($info->{architecture})"; next;
        }
        for my $name (@{$info->{imports}}) {
            next unless $name =~ /\A[^\\\/:\x00\r\n]+[.]dll\z/i;
            if ($arg{system}->($name)) {
                push @edges,{parent=>$path,name=>$name,state=>'System dependency'}; next;
            }
            my @found=grep {-f $_} (@{$by_name{lc $name}//[]},
                map {File::Spec->catfile($_,$name)} (dirname($path),@{$arg{dirs}}));
            my %unique; @found=grep {!$unique{$canonical->($_)}++} @found;
            if (@found != 1) {
                my $state=@found?'Ambiguous dependency':'Missing dependency';
                push @blocked,"$state: $path -> $name" . (@found?" (".join(', ',@found).")":'');
                push @edges,{parent=>$path,name=>$name,state=>$state};
                next;
            }
            my $resolved=$found[0]; $selected{$canonical->($resolved)}=$resolved;
            push @edges,{parent=>$path,name=>$name,path=>$resolved,state=>'Resolved import'};
            push @queue,$resolved;
        }
    }
    return {paths=>[sort values %selected],edges=>\@edges,warnings=>\@warnings,blocked=>\@blocked};
}
1;
