package App::Martha::BatchBuild;
use strict;
use warnings;
use Cwd qw(abs_path);
use File::Basename qw(dirname basename);
use File::Spec;
use File::Path qw(make_path);
use File::Temp ();
use Time::HiRes qw(time sleep);
use App::Martha ();
use App::Martha::CommandRequest ();
use App::Martha::ProjectFormat ();
use App::Martha::FileOps ();
use App::Martha::InputKeys ();
use App::Martha::Profiles ();
use JSON::PP ();
# Use the same MyFrame handlers, project serializer and asynchronous queue
# as Package App. This desktop-backed adapter is the first CLI milestone.
sub run {
    my ($r,$factory)=@_;
    my ($app,$frame,$error,$ok,$saved);
    print STDERR App::Martha::release_label()." - batch build\n";
    my $project=$r->{project};
    my ($lock,$job_lock);
    eval {
        # Serialize competing batch invocations without holding the GUI writer lock.
        $job_lock=App::Martha::FileOps::_lock("$project.batch");
        $lock=App::Martha::FileOps::_lock($project);
        my $existing=App::Martha::FileOps::fingerprint($project);
        my $data;
        if (length $existing) {
            my $bytes=App::Martha::FileOps::read_bytes($project);
            die "Project changed while opening.\n" unless App::Martha::InputKeys::bytes_hash($bytes) eq $existing;
            $data=App::Martha::ProjectFormat::parse($bytes);
            my $decoded=App::Martha::Profiles::decode_project_paths($data,$project);
            my $entry=(-f ($decoded->{perl_script_path}//'') ? abs_path($decoded->{perl_script_path}) : undef) // die "Saved project entry missing.\n";
            die "Existing project has a different entry. Open its .wxp explicitly.\n"
                if $r->{entry} && lc(abs_path($r->{entry})//'') ne lc($entry);
            # Decode may modify nested references, so pass a fresh parse to the GUI loader.
            $data=App::Martha::ProjectFormat::parse($bytes);
        } else {
            die "Project file missing: $project\n" unless $r->{entry};
            $data={format=>'wxperl-helper-project',version=>9,
                source_root=>$r->{root},perl_script_path=>$r->{entry},
                iss_fields=>{app_version=>'1.0.0',launch_after=>1,launch_checked=>1,desktop_icon=>1,install_scope=>0}};
        }
        my $perlroot=dirname(dirname(abs_path($^X)//$^X));
        my $decoded=App::Martha::Profiles::decode_project_paths(
            JSON::PP->new->decode(JSON::PP->new->encode($data)),$project);
        my $source=(-f ($decoded->{perl_script_path}//'') ? abs_path($decoded->{perl_script_path}) : undef) // die "Perl script missing.\n";
        die "Copy installed scripts into a writable project directory before building.\n"
            if App::Martha::CommandRequest::inside($perlroot,$source);
        # Release the short file-write lock before using the GUI's own CAS writer.
        close $lock; undef $lock;
        $app=$factory->(); $frame=$app->GetTopWindow;
        $frame->{_batch_build}=1; $frame->{_verbose_diagnostics}=$r->{verbose}?1:0;
        $frame->Hide;
        $frame->_apply_project_state($data,$project);
        $frame->{_project_saved_path}=$project;
        $frame->{_project_file_hash}=$existing;
        $frame->{iss_app_version}->ChangeValue($r->{version}) if defined $r->{version};
        $frame->_seed_iss_fields_from_script;
        unless (length($frame->{iss_appid}->GetValue//'') && $frame->{iss_appid}->GetValue ne 'not yet generated ...') {
            $frame->generate_iss_appid_guid;
        }
        if (@{$r->{force_modules}}) {
            my %seen;
            $frame->{_force_modules}=[grep {!$seen{$_}++} @{$frame->{_force_modules}//[]},@{$r->{force_modules}}];
        }
        for my $key (qw(icon welcome header)) {
            my $path=$r->{$key} // next;
            $path=artwork($frame,$key,$path);
            my $field=$key eq 'icon'?'app_icon':$key;
            $frame->{"art_$field"}->SetValue($frame->_path_for_project_field($path));
        }
        $frame->_sync_derived_fields;
        die "Could not save the project.\n" unless $frame->_save_project_to_path($project,!length($existing),$existing);
        $saved=1;
        $frame->_start_package_operation($r->{target},$r->{rebuild});
        # Yield lets the real GUI timer deliver worker events. No alternate packer.
        my $deadline=time+900;
        while ($frame->{_package_operation} || $frame->{_build_in_progress}
                || $frame->{_installer_build_in_progress} || $frame->{_packaging_active}) {
            die "Build timed out. Inspect the project and log.\n" if time>$deadline;
            $app->Yield; $frame->_drain_worker_queue; sleep .10;
        }
        my $state=$frame->_operation_state;
        require App::Martha::PackagePlan;
        die "Requested build did not complete. Review the log.\n"
            unless App::Martha::PackagePlan::completed_for(
                $frame->{_last_package_operation_result}, $r->{target}, $r->{rebuild});
        die "Requested artifact is not current. Open $project in Martha for details.\n"
            unless $state->{build} && ($r->{target} eq 'exe' || $state->{installer});
        if ($r->{zip}) {
            my $zip = $frame->_export_portable_zip(0);
            die "ZIP export did not produce a verified new file.\n" unless $zip && $frame->_packaging_snapshot(1)->{zipped};
        }
        $ok=1;
        1;
    } or $error=$@||"Packaging failed.\n";
    if ($frame && $saved && !$frame->{_build_in_progress} && !$frame->{_installer_build_in_progress} && !$frame->{_packaging_active}) {
        eval { $frame->_save_project_to_path($project) or die "Could not save project state.\n"; 1 }
            or do {$error=($error//'').$@; $ok=0};
        if ($ok) {
            print JSON::PP->new->canonical->encode({project=>$project,exe=>$frame->_built_exe_path,
                installer=>$r->{target} eq 'installer' ? $frame->{_iss_last_installer_path}:undef,
                zip=>$r->{zip}?$frame->{_zip_path}:undef,version=>$App::Martha::VERSION}),"\n";
        }
        $frame->Destroy;
    }
    print STDERR $error if $error;
    return $ok && !$error?0:1;
}
sub artwork {
    my ($frame,$key,$path)=@_;
    require Wx;
    if ($key eq 'icon' && $path !~ /[.]ico\z/i) {
        return $frame->_convert_branding_icon($path) // die "Icon conversion failed.\n";
    }
    die "Artwork larger than 32 MiB.\n" if -s $path > 32*1024*1024;
    my $image=Wx::Image->new($path,Wx::wxBITMAP_TYPE_ANY());
    die "Cannot decode artwork: $path\n" unless $image->IsOk && $image->GetWidth*$image->GetHeight<=16_000_000;
    my $dir=File::Spec->catdir($frame->_project_root_path,'branding');
    die "Branding directory is a link.\n" if -l $dir;
    make_path($dir);
    my ($ext,$bytes);
    if ($key eq 'icon' || $path =~ /[.](?:png|bmp)\z/i) {
        ($ext)=$path=~/[.]([^.]+)\z/;
        $bytes=App::Martha::FileOps::read_bytes($path);
    } else {
        my $scratch=File::Temp->newdir(DIR=>$dir,CLEANUP=>1);
        my $png=File::Spec->catfile("$scratch",'art.png');
        die "Could not convert artwork to PNG.\n" unless $image->SaveFile($png,Wx::wxBITMAP_TYPE_PNG());
        $ext='png'; $bytes=App::Martha::FileOps::read_bytes($png);
    }
    my $hash=App::Martha::InputKeys::bytes_hash($bytes);
    my $dest=File::Spec->catfile($dir,"$key-$hash.".lc($ext));
    my $existing=App::Martha::FileOps::fingerprint($dest);
    die "Branding file conflict: $dest\n" if length($existing) && $existing ne $hash;
    App::Martha::FileOps::write_bytes($dest,$bytes,'') unless length $existing;
    return $dest;
}
1;
