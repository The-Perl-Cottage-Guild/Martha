package App::Martha::Profiles;

use strict;
use warnings;
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Spec;
use JSON::PP ();

sub decode_profiles {
    my ($json) = @_;
    my $profiles = eval { JSON::PP::decode_json($json // '[]') };
    die "The saved Perl profiles are unreadable. Their settings were preserved.\n"
        unless ref($profiles) eq 'ARRAY';
    my %seen;
    for my $profile (@$profiles) {
        die "A saved Perl profile is invalid. Its settings were preserved.\n"
            unless ref($profile) eq 'HASH'
                && ($profile->{id} // '') =~ /\A[0-9a-f-]+\z/i && !$seen{$profile->{id}}++
                && defined($profile->{name}) && !ref($profile->{name}) && length($profile->{name})
                && defined($profile->{perl}) && !ref($profile->{perl})
                && ref($profile->{dlls}) eq 'ARRAY';
    }
    return $profiles;
}

sub fingerprint {
    my ($env) = @_;
    return {} unless $env && $env->{perlVersion} && $env->{architecture} && $env->{wxVersion};
    return {
        map { ($_ => $env->{$_} // '') } qw(perlVersion architecture wxVersion wxWidgetsVersion pdlVersion)
    };
}

sub read_fingerprint {
    my ($input) = @_;
    return {} unless ref($input) eq 'HASH';
    return { map { $_ => $input->{$_} } grep { defined($input->{$_}) && !ref($input->{$_}) }
        qw(perlVersion architecture wxVersion wxWidgetsVersion pdlVersion) };
}

sub read_modes {
    my ($input) = @_;
    return {} unless ref($input) eq 'HASH';
    my %modes;
    for my $mode (qw(release console)) {
        my $settings = $input->{$mode};
        next unless ref($settings) eq 'HASH';
        $modes{$mode} = {
            (map { $_ => $settings->{$_} } grep { defined($settings->{$_}) && !ref($settings->{$_}) }
                qw(dist release exe local_environment_id pcdem_environment_id environment_name)),
            environment_requirements => read_fingerprint($settings->{environment_requirements}),
        };
    }
    return \%modes;
}

sub matches_environment {
    my ($expected, $env) = @_;
    my $actual = fingerprint($env);
    return !grep { ($actual->{$_} // '') ne $expected->{$_} } keys %$expected;
}

sub canonical_path {
    my ($path) = @_;
    return unless defined($path) && length($path);
    my $full = abs_path($path);
    return unless defined $full;
    if ($^O eq 'MSWin32') {
        require Win32;
        (my $native = $full) =~ tr{/}{\\};
        my $long = Win32::GetLongPathName($native);
        $full = $long if defined($long) && length($long);
        $full =~ tr{\\}{/};
    }
    return $full;
}

sub relative_inside {
    my ($base, $path) = @_;
    return unless length($base // '') && length($path // '');
    my $relative = File::Spec->abs2rel($path, $base);
    return if File::Spec->file_name_is_absolute($relative);
    return if grep { $_ eq '..' } File::Spec->splitdir($relative);
    return $relative;
}

sub dlls_for {
    my ($root, @relative) = @_;
    my @dlls;
    for my $item (@relative) {
        die "Invalid path in the Perl profile's DLL list.\n"
            if !defined($item) || ref($item) || $item !~ /\.dll\z/i
                || File::Spec->file_name_is_absolute($item) || $item =~ /:/
                || grep { $_ eq '..' } File::Spec->splitdir($item);
        my $candidate = File::Spec->rel2abs($item, $root);
        my $resolved = -f $candidate ? canonical_path($candidate) : undef;
        die "Profile DLL is missing: $candidate\n" unless defined $resolved;
        die "Profile DLL points outside the selected Perl: $candidate\n"
            unless defined relative_inside(canonical_path($root), $resolved);
        push @dlls, $resolved;
    }
    return @dlls;
}

sub encode_project_paths {
    my ($data, $path, $root) = @_;
    return $data unless length($path // '') && length($root // '');
    my $dir = dirname(File::Spec->rel2abs($path));
    my $relative = relative_inside($dir, $root);
    $data->{source_root} = defined($relative) ? $relative : $root;
    for my $field (qw(perl_script_path makefile_saved_path iss_saved_path)) {
        my $old = $data->{$field} // '';
        $data->{$field} = relative_inside($root, $old) // $old if length $old;
    }
    for my $field (qw(dist release)) {
        my $old = $data->{makefile_fields}{$field} // '';
        $data->{makefile_fields}{$field} = relative_inside($root, $old) // $old
            if File::Spec->file_name_is_absolute($old);
    }
    $data->{always_include} = [map { relative_inside($root, $_) // $_ } @{$data->{always_include}}];
    # Generated commands can contain absolute paths. Remember where they were
    # prepared so the loader can require review after a move.
    $data->{build_file_root} = $root if $data->{makefile_text} || $data->{iss_preview_text};
    delete $data->{makefile_fields}{cbin};
    return $data;
}

sub decode_project_paths {
    my ($data, $path) = @_;
    return $data unless ($data->{version} // 0) >= 7 && length($data->{source_root} // '');
    my %project = %$data;
    my $dir = dirname(File::Spec->rel2abs($path));
    my $root = File::Spec->rel2abs($project{source_root}, $dir);
    $project{source_root} = $root;
    for my $field (qw(perl_script_path makefile_saved_path iss_saved_path)) {
        my $value = $project{$field} // '';
        $project{$field} = File::Spec->rel2abs($value, $root) if length $value;
    }
    $project{always_include} = [map { File::Spec->rel2abs($_, $root) }
        grep { defined && !ref && length } @{ref($data->{always_include}) eq 'ARRAY' ? $data->{always_include} : []}];
    return \%project;
}

1;
