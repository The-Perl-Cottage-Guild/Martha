use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use File::Spec;
use App::Martha::MakeRecipe ();
my %args = (release_label=>'Martha test',origin=>"# Martha Perl: strawberry\n",build_source=>'app.pl',
    source_digest=>'b'x64,cbin=>'C:/Tools/bin',dist=>'dist folder',release=>'release folder',exe=>'app.exe',
    host_perl=>'C:/Tools/perl.exe',module_root=>'C:/Tools/lib',expected_subsystem=>2,
    pack_command=>'pp --gui -o "$(STAGED)" app.pl',icon_recipe=>'');
my $mk = App::Martha::MakeRecipe::render(%args);
like($mk,qr/^\.DEFAULT_GOAL := all$/m,'bare make selects all');
like($mk,qr/^\.PHONY: .*martha-candidate/m,'action targets are phony');
unlike($mk,qr/\b(?:del|rmdir|move)\s+\//i,'no wildcard deletion or blind publication');
like($mk,qr/standalone_build\(\@ARGV\).* 2$/m,'standalone finalizer validates GUI subsystem');
like($mk,qr/^martha-candidate: prepdirs\n\t\@if "\$\(STAGED\)"=="" exit \/b 1/m,'candidate target rejects missing staging path');
like($mk,qr/if exist .*STAGED.*exit \/b 1/,'candidate refuses pre-existing file');
my $console = App::Martha::MakeRecipe::render(%args,expected_subsystem=>3,pack_command=>'pp -o "$(STAGED)" app.pl');
like($console,qr/standalone_build\(\@ARGV\).* 3$/m,'standalone finalizer validates console subsystem');
unlike($console,qr/--gui/,'console command stays console');
SKIP: {
    skip 'Portable GNU make dry-run requires UNIX fixture shell', 3 if $^O eq 'MSWin32';
    my $make = qx{sh -c 'command -v make'}; chomp $make;
    skip 'GNU make not available', 3 unless $make && -x $make;
    my $dir = tempdir(CLEANUP=>1);
    my $path = File::Spec->catfile($dir,'Martha test.mk');
    open my $fh,'>',$path or die $!; print {$fh} $mk; close $fh;
    my $dry = sub {
        open my $pipe,'-|',$make,'-n','-f',$path,'SHELL=/bin/sh',@_ or die $!;
        local $/; my $result=<$pipe>; close $pipe or die "dry run failed";
        return $result;
    };
    is($dry->(),$dry->('all'),'bare and explicit all choose identical build plan');
    like($dry->('all'),qr/standalone_build/,'default is build, not clean');
    unlike($dry->('clean'),qr/\b(?:del|rm|move)\b/,'clean dry run only explains no-op');
}
my $edited = App::Martha::MakeRecipe::render(%args, source_digest=>'c'x64);
like(App::Martha::MakeRecipe::describe_difference($mk,$edited),qr/Source fingerprint changed; generated build commands are unchanged/,'source-only regeneration explained accurately');
like(App::Martha::MakeRecipe::describe_difference($mk,$console),qr/First difference on line \d+/,'actual change is described');
my $crlf = $mk; $crlf =~ s/\n/\r\n/g;
is(App::Martha::MakeRecipe::describe_difference($mk,$crlf),'Only line endings changed.','line ending difference explained');
done_testing;
