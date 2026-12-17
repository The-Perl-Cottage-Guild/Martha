package App::Martha::ControlState;
use strict;
use warnings;

# The facts describe the active working project, independently of whether a
# .wxp has been saved. Configuration is deliberately possible before building.
sub evaluate {
    my ($f) = @_;
    my ($known,$root,$source,$saved,$idle,$perl) =
        ($f->{known},$f->{root},$f->{source},$f->{saved_makefile},!$f->{busy},$f->{perl});
    my $make = $root && ($source || $saved || $f->{pending});
    my $config = $known && $idle;
    my $branding = $root && $idle;
    my $editing = $make && $idle;
    my %on;
    my $set = sub { my ($value,@keys)=@_; $on{$_}=$value?1:0 for @keys };
    $set->($make,'makefile_tab');
    $set->($root,'inno_container');
    $set->($idle,qw(project_new project_open project_import project_quick menu_quick_script menu_quick_folder menu_quick_archive menu_new_project menu_open_project
        menu_import_source project_environment_choice menu_environment menu_optional_tools
        menu_preferences));
    $set->($config,qw(perl_script_path button_browse_pl project_save menu_save_project menu_save_project_as project_mode_choice
        package_version package_version_increment makefile_cbin makefile_dist makefile_exe makefile_release
        makefile_btn_browse_cbin makefile_btn_browse_dist makefile_btn_browse_exe makefile_btn_browse_release));
    $set->($idle && $source,'edit_source');
    $set->($known && $idle,'menu_provenance');
    $set->($editing,qw(force_modules_button shared_libraries_button resources_button load_makefile));
    $set->($editing && $source && $perl,qw(review_dependencies_button find_dlls_button button_3));
    $set->($editing && $f->{pending},'save_makefile_button');
    $set->($editing && ($saved || $f->{pending}),'button_1');
    $set->($editing && $perl && $saved && !$f->{scan_stale},'button_2');
    $set->($branding,qw(iss_app_name iss_app_publisher iss_appid iss_output_base iss_app_version
        iss_install_scope iss_chk_desktop_icon iss_chk_launch iss_btn_gen_guid button_6 iss_preview restore_branding));
    $set->($branding && $f->{launch},'iss_chk_launch_checked');
    $set->($branding && $f->{form_ready} && $f->{branding_valid},'iss_btn_generate');
    $set->($branding && $source && ($f->{preview} || $f->{form_ready} && $f->{branding_valid}),'iss_btn_save');
    $set->($branding && ($f->{saved_iss} || $source && ($f->{preview} || $f->{form_ready} && $f->{branding_valid})),'edit_iss');
    $set->($branding && $source && $f->{compiler} &&
        ($f->{custom} || $f->{current_exe} && $f->{form_ready} && $f->{branding_valid}), 'iss_btn_compile');
    $set->($branding && $f->{current_installer}, 'button_7');
    for my $key (qw(app_icon setup_icon start_icon desktop_icon welcome header)) {
        my $active = $branding && ($key ne 'desktop_icon' || $f->{desktop});
        $set->($active,"art_$key","choose_$key");
        $set->($active && $f->{artwork}{$key},"preview_$key");
        $set->($active && $f->{art_writable},"convert_$key") if $key =~ /_icon$/;
    }
    my $reason = !$known ? 'Create, open or import a project to begin.'
        : !$root ? 'The project folder is unavailable. Locate the Perl source to continue.'
        : !$source ? 'Choose a Perl source for this project.'
        : !$perl ? 'Choose an available Perl environment to build.'
        : !$f->{compiler} ? 'Choose ISCC.exe in Config > Preferences to build an installer.'
        : !$f->{branding_valid} ? 'Correct missing or invalid artwork on Branding.'
        : '';
    return {enabled=>\%on,reason=>$reason};
}
1;
