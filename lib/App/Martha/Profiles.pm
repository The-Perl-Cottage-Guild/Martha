package App::Martha::Profiles;

use strict;
use warnings;
use Cwd qw(abs_path);
use File::Basename qw(dirname basename);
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

# Use a single identity for existing files and future output paths.
sub path_key {
    my ($path) = @_;
    return '' unless defined($path) && length($path);
    my $key = -e $path ? canonical_path($path) : undef;
    unless (defined $key) {
        my $absolute = File::Spec->canonpath(File::Spec->rel2abs($path));
        my $parent = dirname($absolute);
        $key = $absolute eq $parent ? $absolute
            : File::Spec->catfile(path_key($parent), basename($absolute));
    }
    if ($^O eq 'MSWin32') {
        $key =~ tr{\\}{/};
        return lc $key;
    }
    return $key;
}

sub relative_inside {
    my ($base, $path) = @_;
    return unless length($base // '') && length($path // '');
    return unless File::Spec->file_name_is_absolute($path);
    my $relative = File::Spec->abs2rel($path, $base);
    return if File::Spec->file_name_is_absolute($relative);
    return if grep { $_ eq '..' } File::Spec->splitdir($relative);
    if (-d $base) {
        my $parent = $path;
        while (!-e $parent) {
            my $next = dirname($parent);
            last if $next eq $parent;
            $parent = $next;
        }
        my ($actual_base, $actual_parent) = (canonical_path($base), canonical_path($parent));
        if (defined($actual_base) && defined($actual_parent)) {
            my $physical = File::Spec->abs2rel($actual_parent, $actual_base);
            return if File::Spec->file_name_is_absolute($physical)
                || grep { $_ eq '..' } File::Spec->splitdir($physical);
        }
    }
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
    $data->{build_file_root} = $root;
    for my $mode (values %{$data->{build_modes} // {}}) {
        for my $field (qw(dist release)) {
            my $value = $mode->{$field} // '';
            $mode->{$field} = relative_inside($root, $value) // $value if File::Spec->file_name_is_absolute($value);
        }
    }
    for my $record (values %{$data->{mode_artifacts} // {}}) {
        for my $field (qw(makefile_saved_path iss_saved_path iss_last_installer_path zip_path last_output_path)) {
            my $value = $record->{$field} // '';
            $record->{$field} = relative_inside($root, $value) // $value if File::Spec->file_name_is_absolute($value);
        }
        if (my $build = $record->{build}) {
            my $value = $build->{exe} // '';
            $build->{exe} = relative_inside($root, $value) // $value if File::Spec->file_name_is_absolute($value);
        }
    }
    if (File::Spec->file_name_is_absolute($data->{zip_folder} // '')) {
        $data->{zip_folder} = relative_inside($root, $data->{zip_folder}) // $data->{zip_folder};
    }
    delete $data->{makefile_fields}{cbin};
    return $data;
}

sub decode_project_paths {
    my ($data, $path) = @_;
    return $data unless ($data->{version} // 0) >= 7 && length($data->{source_root} // '');
    my %project = %{JSON::PP->new->decode(JSON::PP->new->encode($data))};
    my $dir = dirname(File::Spec->rel2abs($path));
    my $root = File::Spec->rel2abs($project{source_root}, $dir);
    $project{source_root} = $root;
    for my $field (qw(perl_script_path makefile_saved_path iss_saved_path)) {
        my $value = $project{$field} // '';
        $project{$field} = File::Spec->rel2abs($value, $root) if length $value;
    }
    $project{always_include} = [map { File::Spec->rel2abs($_, $root) }
        grep { defined && !ref && length } @{ref($data->{always_include}) eq 'ARRAY' ? $data->{always_include} : []}];
    my $old = $project{build_file_root} // '';
    my $moved = length($old) && path_key($old) ne path_key($root);
    # v7 stored nested paths as absolute. Map those under the recorded root.
    my $rebase = sub {
        my ($value, $write) = @_;
        return '' unless length($value // '');
        if (File::Spec->file_name_is_absolute($value)) {
            if ($moved && defined(my $relative = relative_inside($old, $value))) {
                return File::Spec->rel2abs($relative, $root);
            }
            return '' if $write && ($moved || !length($old));
            return $value;
        }
        my $absolute = File::Spec->rel2abs($value, $root);
        return '' if $write && !defined(relative_inside($root, $absolute));
        return $absolute;
    };
    if ($moved || !length($old)) {
        for my $field (qw(makefile_saved_path iss_saved_path)) {
            $project{$field} = $rebase->($data->{$field}, 1);
        }
        my %modes = (%{$project{build_modes} // {}}, active => $project{makefile_fields} // {});
        for my $mode (keys %modes) {
            my $fields = $modes{$mode};
            for my $field (qw(dist release)) {
                my $value = $fields->{$field} // '';
                next unless length $value;
                my $safe = $rebase->($value,1);
                $fields->{$field} = $safe ? (relative_inside($root,$safe) // $safe)
                    : $field . (($mode eq 'console' || ($mode eq 'active' && ($project{build_mode} // '') eq 'console')) ? '-console' : '');
            }
        }
        $project{makefile_stale} = 1 if length($project{makefile_text} // '');
        $project{review_installer_preview} = 1 if length($project{iss_preview_text} // '');
        $project{packaging_checks} = {};
    }
    for my $field (qw(makefile_saved_path iss_saved_path)) {
        if (length($data->{$field} // '') && !File::Spec->file_name_is_absolute($data->{$field})) {
            $project{$field} = $rebase->($data->{$field}, 1);
        }
    }
    $project{zip_folder} = $rebase->($project{zip_folder},1) if length($project{zip_folder} // '');
    for my $record (values %{$project{mode_artifacts} // {}}) {
        for my $field (qw(makefile_saved_path iss_saved_path iss_last_installer_path zip_path last_output_path)) {
            $record->{$field} = $rebase->($record->{$field}, 1) if length($record->{$field} // '');
        }
        if ($moved || !length($old)) {
            delete @{$record}{qw(recipe_input_key pending_recipe_key iss_disk_hash iss_managed_disk_hash build checks results result_keys attempts compiled_package installer_stamp installer_hash iss_has_compiled iss_last_compile_exit iss_last_installer_path zip_stamp zip_path zip_hash zip_input_key last_output_path)};
            $record->{scan_failed} = 1;
            $record->{review_installer_preview} = 1 if length($record->{iss_preview} // '');
        } elsif ($record->{build} && length($record->{build}{exe} // '')) {
            $record->{build}{exe} = path_key($rebase->($record->{build}{exe},0));
        }
    }
    return \%project;
}

1;
