package App::Martha::ProjectFormat;
use strict;
use warnings;
use JSON::PP ();
use File::Spec;

sub _scalar { !defined($_[0]) || !ref($_[0]) }
# JSON booleans are blessed references after decoding. Only the documented
# boolean fields may accept them; never relax validation of paths or objects.
my %boolean_field = map { $_ => 1 } qw(overwrite_makefile overwrite_installer review_installer_preview makefile_stale
    scan_failed iss_has_compiled desktop_icon launch_after launch_checked kill_running);
sub _object {
    my ($value, $where, $scalars, $objects, $arrays) = @_;
    die "$where must be an object\n" unless ref($value) eq 'HASH';
    my %scalar = map { $_ => 1 } split ' ', $scalars // '';
    for my $key (keys %$value) {
        my $v = $value->{$key};
        my $field = "$where.$key";
        if ($scalar{$key}) {
            if ($where eq 'Project.branding') {
                # Desktop artwork is a path, not the desktop shortcut boolean.
                # _37 treated a blank path as an empty false flag and wrote 0.
                die "$field must be a scalar path\n" if !_scalar($v);
                $v = $value->{$key} = '' if !defined($v) || $v eq '0';
                die "Invalid artwork path in $field\n" if $v =~ /[\x00\r\n]/;
            } elsif ($boolean_field{$key} && JSON::PP::is_bool($v)) {
                $v = $value->{$key} = $v ? 1 : 0;
            } elsif ($boolean_field{$key} && defined($v) && !ref($v) && $v eq '') {
                # Older Perl comparisons may produce the empty false scalar.
                $v = $value->{$key} = 0;
            }
            die "$field must be a scalar\n" unless _scalar($v);
        } elsif (exists $objects->{$key}) {
            $objects->{$key}->($v, $field);
        } elsif (exists $arrays->{$key}) {
            die "$field must be an array of strings\n" unless ref($v) eq 'ARRAY' && !grep { !defined($_) || ref($_) } @$v;
        } else {
            die "$field is not recognized; open this project with the version that created it\n";
        }
    }
}
sub _flat {
    my ($value, $where) = @_;
    die "$where must contain scalar values\n" unless ref($value) eq 'HASH' && !grep { !_scalar($_) } values %$value;
}
sub _tree {
    my ($v, $where) = @_;
    die "$where must be an object\n" unless ref($v) eq 'HASH';
    for my $kind (keys %$v) {
        die "Unknown provenance kind $kind\n" unless $kind eq 'perl' || $kind eq 'dll';
        my $snapshot = $v->{$kind};
        die "$where.$kind must contain entries\n"
            unless ref($snapshot) eq 'HASH' && ref($snapshot->{entries}) eq 'ARRAY';
        my %metadata = %$snapshot; delete $metadata{entries};
        _object(\%metadata, "$where.$kind", 'time martha mode perl environment source', {}, {});
        for my $row (@{$snapshot->{entries}}) {
            die "$where.$kind contains an invalid entry\n"
                unless ref($row) eq 'HASH' && defined($row->{name}) && !ref($row->{name})
                    && ref($row->{evidence}) eq 'ARRAY';
            my %entry = %$row; delete $entry{evidence};
            _object(\%entry, "$where.$kind.entry", 'name path state version resolution', {}, {});
            _object($_, "$where.$kind.evidence", 'method required_by', {}, {}) for @{$row->{evidence}};
        }
    }
}
sub validate {
    my ($data) = @_;
    die "Not a Martha project\n" unless ref($data) eq 'HASH' && !ref($data->{format})
        && ($data->{format} // '') eq 'wxperl-helper-project';
    die "Unsupported project version; this Martha reads versions 1–9\n"
        unless !ref($data->{version}) && ($data->{version} // 1) =~ /\A[1-9]\z/;
    my $fingerprint = sub { _object($_[0], $_[1], 'perlVersion architecture wxVersion wxWidgetsVersion pdlVersion', {}, {}) };
    my $mode = sub {
        _object($_[0], $_[1], 'dist release exe local_environment_id pcdem_environment_id environment_name',
            { environment_requirements => $fingerprint }, {});
    };
    my $stages = sub { _object($_[0], $_[1], 'source build exe zip installer install', {}, {}) };
    my $artifact = sub {
        _object($_[0], $_[1], 'makefile_saved_path generated_makefile generated_recipe_hash recipe_input_key pending_recipe_key pending_makefile scan_failed iss_saved_path generated_iss_hash iss_disk_hash iss_managed_disk_hash review_installer_preview iss_last_installer_path iss_has_compiled iss_last_compile_exit compiled_package installer_stamp installer_hash zip_path zip_stamp zip_hash zip_input_key last_output_path iss_preview',
            { checks => $stages, results => $stages, result_keys => $stages, attempts => sub { _object($_[0], $_[1], "", { map { $_ => sub { _object($_[0], $_[1], "key time finished exit result reason", {}, {}) } } qw(source build exe zip installer install) }, {}) }, build => sub { _object($_[0], $_[1], 'inputs stamp recipe exe environment configuration hash time native_hash native_stamp evidence_key evidence_json operation_id', {}, {}) } }, {});
    };
    _object($data, 'Project',
        'format version overwrite_makefile overwrite_installer build_mode zip_folder local_environment_id environment_name review_installer_preview pcdem_environment_id makefile_stale installer_tab selected_tab perl_script_path source_root build_file_root makefile_saved_path makefile_text iss_saved_path iss_preview_text txt_cmd_io',
        {
            build_modes => sub { _object($_[0], $_[1], '', {release=>$mode, console=>$mode}, {}) },
            mode_artifacts => sub { _object($_[0], $_[1], '', {release=>$artifact, console=>$artifact}, {}) },
            zip_exports => \&_flat, environment_requirements => $fingerprint,
            packaging_checks => $stages, dependency_provenance => \&_tree,
            source_origin => sub { _flat(@_) if defined $_[0] },
            makefile_fields => sub { _object($_[0], $_[1], 'cbin dist release exe', {}, {}) },
            branding => sub { _object($_[0], $_[1], 'app_icon setup_icon start_icon desktop_icon welcome header', {}, {}) },
            iss_fields => sub { _object($_[0], $_[1], 'app_name app_version app_publisher appid output_base install_scope desktop_icon launch_after launch_checked kill_running app_exe dist_exe_path output_dir icon_path iss_exe', {}, {}) },
        },
        { map { $_=>1 } qw(package_choices force_modules resources always_include) });
    die "Unknown startup behavior\n" if defined($data->{build_mode}) && $data->{build_mode} !~ /\A(?:release|console)\z/;
    for my $key (qw(installer_tab selected_tab)) {
        die "Invalid $key\n" if defined($data->{$key}) && $data->{$key} !~ /\A[0-4]\z/;
    }
    my $iss = $data->{iss_fields} // {};
    $iss->{icon_path} = '' if defined($iss->{icon_path}) && $iss->{icon_path} eq '0';
    my @records = ($data, $iss, values %{$data->{mode_artifacts} // {}});
    for my $record (@records) {
        for my $field (qw(overwrite_makefile overwrite_installer review_installer_preview makefile_stale scan_failed iss_has_compiled desktop_icon launch_after launch_checked kill_running)) {
            die "Invalid boolean $field\n" if defined($record->{$field}) && $record->{$field} !~ /\A[01]\z/;
        }
        for my $field (qw(makefile_saved_path iss_saved_path source_root build_file_root perl_script_path zip_folder iss_last_installer_path zip_path last_output_path)) {
            die "Invalid path in $field\n" if defined($record->{$field}) && $record->{$field} =~ /[\x00\r\n]/;
        }
    }
    for my $profile ($data, values %{$data->{build_modes} // {}}) {
        die "Invalid local Perl environment ID\n" if length($profile->{local_environment_id} // '')
            && $profile->{local_environment_id} !~ /\A[0-9a-f-]+\z/i;
    }
    if (($data->{version} // 1) >= 8) {
        for my $mode ($data->{makefile_fields} // {}, values %{$data->{build_modes} // {}}) {
            die "EXE must be a filename in schema 8\n" if ($mode->{exe} // '') =~ m{[/\\:\x00\r\n]};
        }
        die "Installer output base must be a filename in schema 8\n" if ($iss->{output_base} // '') =~ m{[/\\:\x00\r\n]};
    }
    die "Invalid installation scope\n" if defined($iss->{install_scope}) && $iss->{install_scope} !~ /\A[01]\z/;
    return $data;
}
sub parse {
    return validate(JSON::PP->new->decode($_[0]));
}
1;
