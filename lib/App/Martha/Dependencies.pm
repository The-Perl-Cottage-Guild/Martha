package App::Martha::Dependencies;

use strict;
use warnings;
use CPAN::Meta ();
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use CPAN::Meta::Requirements ();
use File::Find ();
use File::Spec;
use Perl::PrereqScanner ();
use PPI ();

sub application_root {
    my ($root, $entry) = @_;
    my $base = abs_path($root) // return $root;
    my $directory = dirname(abs_path($entry) // return $root);
    my $relative = File::Spec->abs2rel($directory, $base);
    return $root if File::Spec->file_name_is_absolute($relative)
        || grep { $_ eq '..' } File::Spec->splitdir($relative);

    while ($directory ne $base) {
        return $directory if -d File::Spec->catdir($directory, 'lib')
            && grep { -f File::Spec->catfile($directory, $_) } qw(Makefile.PL Build.PL META.json META.yml cpanfile);
        my ($volume, $folders, $name) = File::Spec->splitpath($directory);
        if ($name =~ /\A(?:bin|script)\z/i) {
            my $parent = dirname($directory);
            return $parent if -d File::Spec->catdir($parent, 'lib');
        }
        my $parent = dirname($directory);
        last if $parent eq $directory;
        $directory = $parent;
    }
    return $root;
}

# A literal use base may inherit from a package already defined earlier in
# the same compilation unit. Keep the original scanned requirement until
# the selected Perl reports that there is no corresponding module file.
# Only mark unambiguous top-level inheritance; direct use/require, parent,
# version constraints and any declaration in another file keep their
# ordinary meaning.
sub scan_local_file {
    my ($scanner, $file) = @_;
    my $doc = PPI::Document->new($file) or die "Cannot parse Perl source: $file\n";
    my $requirements = $scanner->scan_ppi_document($doc);
    my (%defined, %possible, %external);
    my $package = '';
    for my $node ($doc->schildren) {
        if ($node->isa('PPI::Statement::Package')) {
            $package = $node->schild(-1)->content eq ';' ? ($node->namespace // '') : '';
        } elsif ($node->isa('PPI::Statement::Sub') && $package) {
            my $name = $node->name // '';
            $defined{$package} = 1 if $name =~ /\A[A-Za-z_]\w*\z/a;
        } elsif ($node->isa('PPI::Statement::Include') && ($node->module // '') eq 'base'
                && $node->type eq 'use' && !$node->module_version) {
            my @args = $node->arguments;
            next unless @args == 1 && $args[0]->isa('PPI::Token::QuoteLike::Words');
            my @parents = $args[0]->literal;
            next unless @parents && !grep { !/\A[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*\z/a } @parents;
            next unless grep { $defined{$_} } @parents;
            for my $parent (@parents) {
                if ($defined{$parent}) { $possible{$parent} = 1 }
                else { $external{$parent} = 1 }
            }
            # The second scan retains real references outside this simple
            # base declaration. The first scan supplies all actual constraints.
            $node->delete;
        }
    }
    my @inline;
    if (%possible) {
        my $remain = $scanner->scan_ppi_document($doc)->as_string_hash;
        my $original = $requirements->as_string_hash;
        @inline = sort grep { !$external{$_} && !exists $remain->{$_}
            && ($original->{$_} // '') eq '0' } keys %possible;
    }
    return ($requirements, \@inline);
}

sub apply_inline_fallbacks {
    my ($checks, $inline) = @_;
    for my $check (@$checks) {
        my $path = $inline->{$check->{module}} // next;
        next unless $check->{state} eq 'Missing' && !$check->{path}
            && ($check->{required} // '') eq '0';
        $check->{state} = 'Included in project';
        $check->{path} = $path;
        $check->{detail} = "Base package defined earlier in $path";
        $check->{resolution} = 'Project file (same-file inheritance)';
    }
    return $checks;
}

sub requirements {
    my ($root, $entry, @forced) = @_;
    $root = application_root($root, $entry);
    require App::Martha::LocalGraph;
    my @declared;
    my @notes;
    for my $name (qw(META.json META.yml)) {
        my $path = File::Spec->catfile($root, $name);
        next unless -f $path;
        my $metadata = CPAN::Meta->load_file($path);
        push @declared, [$metadata->effective_prereqs->requirements_for('runtime','requires'),'CPAN metadata',$path];
        last;
    }
    push @notes, "cpanfile present: declarations not executed; review requirements manually."
        if -f File::Spec->catfile($root,'cpanfile');
    my $forced_req=CPAN::Meta::Requirements->new;
    $forced_req->add_minimum($_,0) for @forced;
    push @declared,[$forced_req,'Project packaging options','Forced module or enabled bundle'];
    my $scanner=Perl::PrereqScanner->new;
    my %inline_files;
    my ($modules,$local,$origins,$dynamic)=App::Martha::LocalGraph::collect(
        entry=>$entry, dirs=>[File::Spec->catdir($root,'lib'),$root],
        declared=>\@declared,scan=>sub {
            my ($file)=@_;
            my ($requirements,$inline)=scan_local_file($scanner,$file);
            $inline_files{$_}{$file}=1 for @$inline;
            return $requirements;
        });
    my %inline;
    for my $module (keys %inline_files) {
        next unless exists $modules->{$module} && $modules->{$module} eq '0';
        my @files = keys %{$inline_files{$module}};
        next unless @files == 1 && !grep {
            $_->{method} ne 'Perl source scan' || $_->{required_by} ne $files[0]
        } @{$origins->{$module}};
        $inline{$module} = $files[0];
    }
    push @notes,@$dynamic;
    for my $addon (sort grep { /\APDL::/ } keys %$modules) {
        $modules->{PDL} //= '0';
        push @{$origins->{PDL}}, { method => 'PDL prerequisite rule', required_by => $addon };
    }
    return wantarray ? ($modules, $local, $origins, \@notes, \%inline) : $modules;
}

# PAR's automatic scan can omit UNIVERSAL.pm although UNIVERSAL::require
# explicitly requires it in a BEGIN block. Include it only when project
# dependency evidence warrants it, not all of the probe's loaded modules.
sub automatic_packaging_modules {
    my ($checks) = @_;
    for my $check (@{$checks // []}) {
        return ('UNIVERSAL') if ($check->{module} // '') =~ /\AUNIVERSAL(?:::require)?\z/;
        for my $observed (@{$check->{observedPerl} // []}) {
            return ('UNIVERSAL') if ($observed->{module_file} // '') =~ m{\AUNIVERSAL(?:[/\\]require)?[.]pm\z};
        }
    }
    return ();
}

# Run by the selected Perl. Keep this probe limited to Perl core modules so
# a second Strawberry installation need not have Martha installed in it.
sub probe_source {
    return <<'PROBE';
use strict;
use warnings;
use CPAN::Meta::Requirements;
use DynaLoader ();
use File::Spec;
use Module::CoreList ();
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
    my %before = %INC;
    my %native_before = map { ($_ => 1) } @DynaLoader::dl_shared_objects;
    my $inc_key;
    if ($module eq 'perl') {
        $check{version} = "$]";
        $check{path} = $^X;
        $check{resolution} = 'Selected Perl executable';
    } elsif (!$pdl_ok && $module =~ /^PDL::/) {
        $check{state} = 'Needs working PDL';
    } elsif ($module eq 'Wx::TextDropTarget') {
        # This wxPerl class lives in the DND extension, not a CPAN module of its own.
        if (eval { require Wx; require Wx::DND; Wx::TextDropTarget->can('new') }) {
            $check{version} = Wx->VERSION . '';
            $inc_key = 'Wx/DND.pm';
        } else {
            $check{state} = 'Load failed';
            $check{detail} = $@ || 'The installed wxPerl DND extension does not provide Wx::TextDropTarget';
        }
    } elsif ($module =~ /\A[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*\z/a) {
        (my $path = "$module.pm") =~ s{::}{/}g;
        $inc_key = $path;
        my $loaded = eval { require $path; 1 };
        # wxPerl defines these classes in Wx.pm rather than in separate .pm files.
        $loaded ||= $INC{'Wx.pm'} && $module =~ /\AWx::(?:App|Frame|Dialog|Panel)\z/
            && $module->can('new');
        $inc_key = 'Wx.pm' if $loaded && !defined $INC{$path} && $INC{'Wx.pm'};
        if (!$loaded) {
            $check{state} = $@ =~ /\ACan't locate \Q$path\E in \@INC/ ? 'Missing' : 'Load failed';
            $check{detail} = "$@";
        } else {
            if ($^O eq 'MSWin32' && $module eq 'Net::SSLeay') {
                $check{runtimeFiles} = [grep { m{[/\\]auto[/\\]Net[/\\]SSLeay[/\\][^/\\]+[.]dll\z}i }
                    @DynaLoader::dl_shared_objects];
            }
            my $version = eval { $module->VERSION };
            $check{version} = "$version" if defined $version;
            if ($module eq 'PDL' && !eval { PDL->import; main::pdl(1, 2, 3)->sum == 6 }) {
                $check{state} = 'Load failed';
                $check{detail} = $@ || 'PDL calculation returned an unexpected result';
            }
        }
    } else {
        next;
    }
    if ($check{state} eq 'Ready' && !eval { $constraints->accepts_module($module, $check{version} // '0') }) {
        $check{state} = 'Version too old or incompatible';
    }
    if (defined $inc_key) {
        if (defined $INC{$inc_key} && !ref $INC{$inc_key}) {
            $check{path} = File::Spec->rel2abs($INC{$inc_key});
            $check{resolution} = 'Loaded by selected Perl';
        } else {
            my ($candidate) = grep { -f $_ } map { File::Spec->catfile($_, $inc_key) }
                grep { !ref } @INC;
            if (defined $candidate) {
                $check{path} = File::Spec->rel2abs($candidate);
                $check{resolution} = 'Perl search path candidate';
            }
        }
    }
    $check{observedPerl} = [map { +{ module_file => $_, path => File::Spec->rel2abs($INC{$_}) } }
        sort grep { (!defined($inc_key) || $_ ne $inc_key) && !exists($before{$_})
            && defined($INC{$_}) && !ref($INC{$_}) && -f $INC{$_} } keys %INC];
    $check{observedDLLs} = [map { File::Spec->rel2abs($_) }
        grep { !$native_before{$_} && /[.]dll\z/i && -f $_ } @DynaLoader::dl_shared_objects];
    $pdl_ok = $check{state} eq 'Ready' if $module eq 'PDL';
    $check{core} = Module::CoreList::is_core($module, undef, $]) ? 1 : 0;
    push @checks, \%check;
}
open my $out, '>:raw', $output or die $!;
print {$out} encode_json(\@checks) or die $!;
close $out or die $!;
PROBE
}

sub stop_installer {
    my ($pid) = @_;
    if ($^O eq 'MSWin32') {
        my $taskkill = File::Spec->catfile($ENV{SystemRoot}, 'System32', 'taskkill.exe');
        return (system { $taskkill } $taskkill, '/PID', $pid, '/T', '/F') == 0;
    }
    return kill 'TERM', -$pid;
}

sub installer_source {
    return <<'INSTALLER';
use strict;
use warnings;
use Config;
use JSON::PP qw(decode_json);
use Errno qw(EACCES EPERM);
use File::Basename qw(dirname);
use File::Spec;
use Fcntl qw(O_WRONLY O_CREAT O_EXCL);

$| = 1;
my ($cpanm, $stop_file, $pid_file) = @ARGV;
if (defined $pid_file) {
    setpgrp(0, 0) or die "Cannot isolate the cpanm process group: $!\n" if $^O ne 'MSWin32';
    my $pending = "$pid_file.tmp";
    open my $pid_output, '>', $pending or die "Cannot record cpanm launcher PID: $!\n";
    print {$pid_output} "$$\n" or die "Cannot write cpanm launcher PID: $!\n";
    close $pid_output or die "Cannot close cpanm launcher PID: $!\n";
    rename $pending, $pid_file or die "Cannot publish cpanm launcher PID: $!\n";
}
END { unlink $pid_file if defined $pid_file; }
exit 130 if defined $stop_file && -e $stop_file;
my $directory = dirname(File::Spec->rel2abs($0));
chdir $directory or die "Cannot open requirements folder $directory: $!\n";

# Keep the install in the selected Perl rather than an inherited local::lib.
delete @ENV{qw(PERL_CPANM_OPT PERL_MM_OPT PERL_MB_OPT PERL_LOCAL_LIB_ROOT PERL5LIB PERLLIB PERL5OPT)};
my $home = $ENV{USERPROFILE} || $ENV{HOME};
$ENV{PERL_CPANM_HOME} ||= File::Spec->catdir($home || $directory, '.cpanm');

print "[cpanm] Working directory: $directory\n";
open my $options_file, '<:raw', 'install-options.json' or die "Cannot read cpanm options: $!\n";
my $options = decode_json(do { local $/; <$options_file> });
close $options_file;
my @common = ($^X, $cpanm);
push @common, '--verbose' if $options->{verbose};
push @common, '--notest' if $options->{notest};
my %checked;
for my $path (@Config{qw(installsitelib installsitearch installsitebin installsitescript)},
        $ENV{PERL_CPANM_HOME}, File::Spec->catdir($ENV{PERL_CPANM_HOME}, 'work')) {
    next unless defined($path) && length($path);
    my $parent = File::Spec->rel2abs($path);
    until (-d $parent) {
        die "Install destination is not a directory: $parent\n" if -e $parent;
        my $next = dirname($parent);
        die "Install destination is unavailable: $path\n" if $next eq $parent;
        $parent = $next;
    }
    next if $checked{$parent}++;
    my $probe = File::Spec->catfile($parent, ".martha-write-check-$$");
    my $file;
    unless (sysopen($file, $probe, O_WRONLY | O_CREAT | O_EXCL)) {
        my ($error, $denied) = ("$!", $! == EACCES || $! == EPERM);
        die "Cannot write to $parent: $error\n"
            . ($denied && $^O eq 'MSWin32'
                ? "Reopen Martha as Administrator or select a writable PGDEM environment.\n" : '');
    }
    close $file or die "Cannot close write check $probe: $!\n";
    unlink $probe or die "Cannot remove write check $probe: $!\n";
    print "[preflight] Writable: $parent\n";
}

# cpanm can read a list of modules from redirected stdin. A GUI install supplies its own list.
open STDIN, "<", File::Spec->devnull or die "Cannot close installer input: $!\n";
exit 130 if defined $stop_file && -e $stop_file;
system {$^X} $^X, $cpanm, '--version';
die "Could not run cpanm with $^X.\n" if $? != 0;

my @requests;
push @requests, ['--installdeps', '.'] if $options->{install};
push @requests, ['--reinstall', @{$options->{reinstall}}] if @{$options->{reinstall}};
my $failed = 0;
for my $request (@requests) {
    exit 130 if defined $stop_file && -e $stop_file;
    my @command = (@common, @$request);
    print '[cpanm] ', join(' ', map { qq{"$_"} } @command), "\n";
    system {$^X} @command;
    my $status = $? == -1 ? 1 : $? & 127 ? 128 + ($? & 127) : $? >> 8;
    $failed ||= $status;
}
exit $failed;
INSTALLER
}

1;
