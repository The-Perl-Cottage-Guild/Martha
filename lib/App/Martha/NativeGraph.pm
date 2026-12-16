package App::Martha::NativeGraph;
use strict;
use warnings;
use File::Spec;
use File::Basename qw(dirname basename);
use Cwd qw(abs_path);
use App::Martha::FileOps ();
# Identical bytes imply identical PE architecture and import/export tables.
# Keep the first candidate in the selected environment's ordered search.
# A failed fingerprint or different bytes is never treated as equivalent.
sub equivalent_paths {
    my ($paths,$cache)=@_;
    $cache //= {};
    return (1,undef) if @$paths < 2;
    my @hash;
    for my $p (@$paths) {
        my $digest = eval { $cache->{$p} //= App::Martha::FileOps::fingerprint($p) };
        return (0,undef) unless defined($digest) && length($digest);
        push @hash,$digest;
    }
    return (0,undef) if grep {$_ ne $hash[0]} @hash;
    return (1,$hash[0]);
}
sub coalesce {
    my (@paths)=@_;
    my (%groups,%hash,@order,@kept,@aliases,@blocked);
    for my $p (@paths) {
        my $key=lc basename($p);
        push @order,$key unless exists $groups{$key};
        push @{$groups{$key}},$p;
    }
    for my $key (@order) {
        my @group=@{$groups{$key}};
        my ($ok,$sha)=equivalent_paths(\@group,\%hash);
        if (!$ok) {
            push @blocked,"Conflicting DLLs share the name $key: ".join(', ',@group);
            next;
        }
        push @kept,$group[0];
        push @aliases,map {+{path=>$group[0],alias=>$_,sha256=>$sha}} @group[1..$#group] if @group>1;
    }
    return {paths=>\@kept,aliases=>\@aliases,blocked=>\@blocked};
}
sub walk {
    my (%arg)=@_;
    my @queue=@{$arg{roots}};
    my (%seen,%selected,@edges,@warnings,@blocked);
    my $canonical=sub { my $p=abs_path($_[0])//$_[0]; $p =~ tr{\\}{/}; $^O eq 'MSWin32'?lc($p):$p };
    my (%by_name,%hash);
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
            my ($equivalent,$sha)=equivalent_paths(\@found,\%hash);
            if (!@found || !$equivalent) {
                my $state=@found?'Ambiguous dependency':'Missing dependency';
                push @blocked,"$state: $path -> $name" . (@found?" (".join(', ',@found).")":'');
                push @edges,{parent=>$path,name=>$name,state=>$state};
                next;
            }
            my $resolved=$found[0]; $selected{$canonical->($resolved)}=$resolved;
            push @edges,{parent=>$path,name=>$name,path=>$resolved,state=>'Resolved import',
                (@found>1 ? (aliases=>[@found[1..$#found]],sha256=>$sha) : ())};
            push @queue,$resolved;
        }
    }
    return {paths=>[sort values %selected],edges=>\@edges,warnings=>\@warnings,blocked=>\@blocked};
}
1;
