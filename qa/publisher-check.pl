use strict;
use warnings;
use Test::More;
use Wx;
use File::Temp qw(tempdir);
use JSON::PP;
use Archive::Zip ();
use File::Path qw(make_path);
use File::Spec;

my $installed = shift or die 'Expected installed Martha script';
open my $file, '<', $installed or die $!;
my $gui = do { local $/; <$file> };
die "Missing app entry point" unless $gui =~ s/my \$app = MyApp->new\(\);\s*\$app->MainLoop\(\);\s*\z/1;/;
eval $gui or die $@;
my $app = MyApp->new;
my $frame = $app->GetTopWindow;
my $dir = tempdir(CLEANUP => 1);
my $project = "$dir/publisher.wxp";

sub check_package_layout {
    my ($stage) = @_;
    $app->Yield;
    my $tab = $frame->{general_config_tab};
    my ($width, $height) = $tab->GetClientSizeWH;
    my @bad;
    my @boxes;
    my %names = map { $frame->{$_}->GetId => $_ } qw(
        package_version package_test_source package_build package_test_exe verbose_output
        package_zip package_installer package_output_folder package_output
        perl_script_path project_root_path project_new project_open project_import project_save project_play
    );
    for my $child ($tab->GetChildren) {
        my $name = $names{$child->GetId} // $child->GetLabel;
        $name ||= ref $child;
        my ($x, $y) = $child->GetPositionXY;
        my ($w, $h) = $child->GetSizeWH;
        push @bad, "$name hidden or outside page ($x,$y ${w}x$h on ${width}x$height)"
            unless $child->IsShown && $w > 0 && $h > 0
                && $x >= 0 && $y >= 0 && $x + $w <= $width && $y + $h <= $height;
        for my $box (@boxes) {
            my ($other, $left, $top, $right, $bottom) = @$box;
            push @bad, "$name overlaps $other"
                if $x < $right && $left < $x + $w && $y < $bottom && $top < $y + $h;
        }
        push @boxes, [$name, $x, $y, $x + $w, $y + $h];
    }
    is($frame->{notebook_1}->GetSelection, 0, "$stage shows Package Application");
    is_deeply(\@bad, [], "$stage shows each control inside the page without overlap");
    my (undef, $log_height) = $frame->{package_output}->GetClientSizeWH;
    cmp_ok($log_height, '>=', $frame->{package_output}->GetCharHeight * 2,
        "$stage leaves room for multiple lines of output");
    return $log_height;
}

for my $name (qw(project_new project_open project_import project_save project_play)) {
    my $button = $frame->{$name};
    ok($button->GetBitmap->IsOk, "$name shows an icon");
    is($button->GetLabel, '', "$name has no visible label");
    my $action = $button->GetName;
    like($button->GetToolTip->GetTip, qr/^\Q$action\E: .+/, "$name explains the action in its tooltip");
    cmp_ok($button->GetSize->GetHeight, '>=', 40, "$name has a large click target");
}
my ($open_left) = $frame->{project_open}->GetPositionXY;
my ($import_left) = $frame->{project_import}->GetPositionXY;
my ($save_left) = $frame->{project_save}->GetPositionXY;
ok($open_left < $import_left && $import_left < $save_left, 'Import appears between Open and Save');
is($frame->{project_mode_choice}->GetName, 'Start up Behavior', 'startup choice has its user-facing name');
is($frame->{project_mode_choice}->GetStringSelection, 'Hide console', 'new projects hide the console by default');
is($frame->{project_mode_choice}->GetString(1), 'Show console', 'startup choice offers a console');
my $save_item = $frame->{menu_save_project};
like($save_item->GetItemLabel, qr/\tCtrl\+S$/i, 'Save Project has the Ctrl+S accelerator');
{
    no warnings 'redefine';
    my $message;
    local *MyFrame::_message_box = sub { $message = $_[0]; return Wx::wxOK() };
    my $save = sub {
        my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_MENU_SELECTED(), $save_item->GetId);
        $event->SetEventObject($frame->GetMenuBar);
        $frame->GetEventHandler->ProcessEvent($event);
    };
    $save->();
    ok(!defined($message) && !$save_item->IsEnabled, 'Save Project stays disabled without a project');
    my $project_path = File::Spec->catfile($dir, 'accelerator.wxp');
    local $frame->{_project_saved_path} = $project_path;
    $frame->_refresh_packaging_dashboard;
    $save->();
    ok(-s $project_path, 'Save Project writes the active project');
    like($message, qr/^Saved:/, 'Save Project reports success');
}
$frame->_reset_project;
{
    no warnings 'redefine';
    my $prefs = File::Spec->catfile($dir, 'recent-projects.ini');
    local *MyFrame::_preferences_config = sub {
        Wx::FileConfig->new('Martha', 'PerlCommunity.org', $prefs, '', Wx::wxCONFIG_USE_LOCAL_FILE());
    };
    local *MyFrame::_message_box = sub {
        return $_[1] eq 'Unsaved Project' ? Wx::wxNO() : Wx::wxOK();
    };
    my $recent_item = $frame->{_recent_projects_item};
    my $file_menu = $frame->GetMenuBar->GetMenu(0);
    my @items = grep { !$_->IsSeparator } $file_menu->GetMenuItems;
    is($items[-2]->GetId, $recent_item->GetId, 'Recent Projects appears directly before Exit');
    my @projects = map { File::Spec->canonpath(File::Spec->catfile($dir, "Recent $_.wxp")) } 1..7;
    for my $path (@projects) {
        ok($frame->_write_text_file($path, encode_json($frame->_project_state_hash($path))), 'wrote a recent project fixture');
        $frame->_remember_project($path);
    }
    is(scalar @{$frame->{_recent_projects}}, 6, 'Recent Projects is capped at six');
    is($frame->{_recent_projects}[0], $projects[6], 'most recent appears first');
    is_deeply(MyFrame::_load_recent_projects(), $frame->{_recent_projects}, 'recent projects reload from preferences');
    my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_MENU_SELECTED(), $frame->{_recent_project_ids}[1]);
    $click->SetEventObject($frame->GetMenuBar);
    $frame->GetEventHandler->ProcessEvent($click);
    is(File::Spec->canonpath($frame->{_project_saved_path}), $projects[5], 'the menu reopens the selected project');
    is($frame->{_recent_projects}[0], $projects[5], 'reopening moves a project to the top');
    is(scalar @{$frame->{_recent_projects}}, 6, 'reopening does not add a duplicate');
    $frame->_reset_project;
}
{
    no warnings 'redefine';
    my $preferences = File::Spec->catfile($dir, 'projects-default.ini');
    local *MyFrame::_preferences_config = sub {
        Wx::FileConfig->new('Martha', 'PerlCommunity.org', $preferences, '', Wx::wxCONFIG_USE_LOCAL_FILE());
    };
    is(MyFrame::_default_projects_folder(), File::Spec->catdir(Wx::StandardPaths::Get()->GetDocumentsDir, 'wxPerl'),
        'new project and import preferences default to Documents/wxPerl');
    my $loose = File::Spec->catfile($dir, 'Existing source.pl');
    ok($frame->_write_text_file($loose, "print 1;\n"), 'wrote an existing source fixture');
    $frame->_use_perl_script($loose);
    my $choice = Wx::wxID_NO();
    my $has_delete;
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        die 'Unexpected exit dialog' unless $dialog->GetTitle eq 'Unsaved Project';
        $has_delete = scalar grep { $_->isa('Wx::Button') && $_->GetId == Wx::wxID_DELETE() } $dialog->GetChildren;
        return $choice;
    };
    ok($frame->_allow_exit, 'defer allows exit without saving a new project');
    ok(!$has_delete && -f $loose, 'an existing source folder cannot be deleted from the exit dialog');
    $frame->_reset_project;
    my $draft = File::Spec->catdir($dir, 'Unsaved import');
    make_path($draft);
    my $marker = File::Spec->catfile($draft, '.martha-draft-fixture');
    ok($frame->_write_text_file($marker, ''), 'wrote a draft ownership marker');
    $frame->{_source_root} = $draft;
    $frame->{_import_draft_marker} = $marker;
    $choice = Wx::wxID_DELETE();
    my $confirm = Wx::wxNO();
    local *MyFrame::_message_box = sub {
        die "Unexpected deletion dialog: $_[0]" unless $_[1] eq 'Delete Imported Folder';
        return $confirm;
    };
    ok(!$frame->_allow_exit && $has_delete && -d $draft, 'declining confirmation keeps the imported folder');
    $confirm = Wx::wxYES();
    ok($frame->_allow_exit && !-d $draft && -f $loose, 'confirmation deletes only the Martha-created folder');
    $frame->_reset_project;
}
ok(!$frame->{project_play}->IsEnabled, 'Play starts disabled');
{
    no warnings 'redefine';
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        is($dialog->GetTitle, 'About Martha', 'opens About Martha');
        my @children = $dialog->GetChildren;
        my %links = map { $_->GetLabel => $_->GetURL }
            grep { $_->isa('Wx::HyperlinkCtrl') } @children;
        ok(!exists $links{PGDEM}, 'PGDEM attribution is absent from About');
        is($links{"Johan Vromans's wxPerl releases"}, 'https://github.com/sciurius/wxPerl/releases',
            'About links to the wxPerl releases');
        like($links{'Community Strawberry Perl portable ZIPs'}, qr{/releases/tag/community-wx-},
            'About links to the portable Strawberry Perl release');
        my ($passage) = grep { $_->isa('Wx::Panel') && $_->GetName =~ /Now it came to pass/ } @children;
        like($passage->GetName, qr/received him.*left me alone.*best part/s,
            'About includes the expanded passage');
        unlike($passage->GetName, qr/\r|\n/, 'Scripture is one paragraph');
        like($passage->GetName, qr/\A38 Now.*39 And she.*40 But Martha.*41 And the Lord.*42 But one/s,
            'all five verse numbers are attached to their verse');
        is($passage->GetFont->GetStyle, Wx::wxFONTSTYLE_ITALIC(), 'passage is italic');
        my ($reference) = grep { $_->isa('Wx::HyperlinkCtrl') && $_->GetLabel =~ /Luke 10:38/ } @children;
        is($reference->GetURL, 'https://drbo.org/cgi-bin/d?b=drb&bk=49&ch=10&l=38-42#x',
            'citation opens Luke 10:38–42 on DRBO.org');
        return Wx::wxID_OK();
    };
    $frame->show_license_dialog;
}

{
    no warnings 'redefine';
    local $frame->{_package_choices} = [1];
    local $frame->{_force_modules} = ['Net::SSLeay'];
    my $visits = 0;
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        $visits++;
        my %boxes = map { $_->GetLabel => $_ } grep { $_->isa('Wx::CheckBox') } $dialog->GetChildren;
        my $bundle = $boxes{'HTTP::Tiny with HTTPS Support'};
        my @members = qw(HTTP::Tiny IO::Socket::SSL Net::SSLeay);
        my $toggle = sub {
            $bundle->SetValue($_[0]);
            my $event = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_CHECKBOX_CLICKED(), $bundle->GetId);
            $event->SetEventObject($bundle);
            $bundle->GetEventHandler->ProcessEvent($event);
        };
        if ($visits == 1) {
            $toggle->(1);
        }
        ok($boxes{$_}->GetValue && !$boxes{$_}->IsEnabled, "$_ is checked and locked with HTTPS")
            for @members;
        if ($visits == 2) {
            $toggle->(0);
            ok($boxes{'HTTP::Tiny'}->GetValue && $boxes{'HTTP::Tiny'}->IsEnabled,
                'removing HTTPS restores prior independent HTTP::Tiny choice');
            ok(!$boxes{'IO::Socket::SSL'}->GetValue && $boxes{'IO::Socket::SSL'}->IsEnabled,
                'removing HTTPS unlocks IO::Socket::SSL');
        }
        return Wx::wxID_OK();
    };
    $frame->edit_force_modules();
    is_deeply([sort $frame->_package_modules()], [qw(HTTP::Tiny IO::Socket::SSL Net::SSLeay)],
        'all bundle modules are passed to packaging once');
    $frame->edit_force_modules();
    is_deeply([sort $frame->_package_modules()], [qw(HTTP::Tiny Net::SSLeay)],
        'independent module choices survive removal of the bundle');
}

if ($^O eq 'MSWin32') {
    require File::Copy;
    my $exe = File::Spec->catfile($dir, 'play.exe');
    like($^X, qr/[.]exe$/i, 'The selected test Perl is an EXE');
    $frame->{makefile_dist}->ChangeValue($dir);
    $frame->{makefile_exe}->ChangeValue('play.exe');
    $frame->_sync_derived_fields;
    ok(!$frame->{project_play}->IsEnabled, 'Missing EXE keeps Play disabled');
    open my $fake, '>', $exe or die $!;
    print {$fake} 'A renamed text file';
    close $fake;
    $frame->_refresh_play_button;
    ok(!$frame->{project_play}->IsEnabled, 'Renamed text file keeps Play disabled');
    File::Copy::copy($^X, $exe) or die $!;
    $frame->_refresh_play_button;
    ok($frame->{project_play}->IsEnabled, 'Existing EXE activates Play before a build');
    ok(!$frame->{package_test_exe}->IsEnabled, 'Run EXE needs a project source when no build is recorded');
    ok(!$frame->{package_zip}->IsEnabled, 'Play does not unlock release actions');
    {
        no warnings 'redefine';
        my $launched;
        local *MyFrame::_launch_project_exe = sub { $launched = $_[1] };
        my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $frame->{project_play}->GetId);
        $click->SetEventObject($frame->{project_play});
        $frame->{project_play}->GetEventHandler->ProcessEvent($click);
        ok($launched && -f $launched, 'Play sends the configured EXE to the shared launcher');
    }
    {
        no warnings 'redefine';
        my ($source_runs, $exe_runs, $answer, $prompt);
        local *MyFrame::_test_project_source = sub { $source_runs++ };
        local *MyFrame::_launch_project_exe = sub { $exe_runs++ };
        local *MyFrame::_message_box = sub { $prompt = $_[0]; return $answer };
        my $source = File::Spec->catfile($dir, 'play-source.pl');
        ok($frame->_write_text_file($source, 'print 1;'), 'write Play source fixture');
        $frame->{perl_script_path}->ChangeValue($source);

        $answer = Wx::wxNO();
        $frame->_play_project;
        like($prompt, qr/from an earlier build/, 'Play identifies an existing EXE from outside the current build');
        is($source_runs, 1, 'Run Source uses the source runner');
        ok(!$exe_runs, 'Run Source skips the existing EXE');

        $answer = Wx::wxYES();
        $frame->_play_project;
        is($exe_runs, 1, 'Run EXE can still launch an existing binary');
        $prompt = undef;
        $frame->{_built_inputs} = $frame->_packaging_source_digest();
        $frame->{_built_stamp} = MyFrame::_output_stamp($exe);
        $frame->{_built_hash} = MyFrame::_output_digest($exe);
        local $frame->{_build_mode} = MyFrame::_pe_subsystem($exe) == 3 ? 'console' : 'release';
        local $frame->{_makefile_saved_path} = File::Spec->catfile($dir, 'play-fixture.mk');
        $frame->_write_text_file($frame->{_makefile_saved_path}, 'fixture recipe') or die $!;
        $frame->{_built_recipe} = $frame->_build_recipe_digest;
        $frame->_mark_makefile_run_complete(0);
        $frame->_play_project;
        is($exe_runs, 2, 'Play runs a freshly built executable directly');
        ok(!defined $prompt, 'Play does not ask about a newly built EXE');
        ok($frame->_write_text_file($source, 'print 2;'), 'edit the source after building');
        $answer = Wx::wxCANCEL();
        $frame->_play_project;
        like($prompt, qr/project has changed/, 'Play prompts when the source changes');
        is($exe_runs, 2, 'cancel leaves the earlier EXE alone');
        $answer = Wx::wxYES();

        unlink $exe or die $!;
        $frame->_refresh_play_button;
        ok($frame->{project_play}->IsEnabled, 'A valid source file alone enables Play');
        $frame->_play_project;
        like($prompt, qr/No usable Windows executable/, 'Play offers source when no EXE is available');
        is($source_runs, 2, 'Source fallback runs the selected script after confirmation');
        $answer = Wx::wxNO();
        $frame->_play_project;
        is($source_runs, 2, 'Declining fallback runs nothing');

        $frame->{perl_script_path}->ChangeValue('');
        $frame->_refresh_play_button;
        ok(!$frame->{project_play}->IsEnabled, 'Play disables when neither source nor EXE is available');
    }
    $frame->_reset_project;
}

my (undef, $notebook_top) = $frame->{notebook_1}->GetPositionXY;
is($notebook_top, 0, 'Notebook starts at the top of the content panel');
my $status = $frame->GetStatusBar;
my $environment = $status->GetStatusText(1);
like($environment, qr/\ACurrent Strawberry Perl \| /, 'The active environment name appears in the bottom status bar');
$frame->SetStatusText('Build status check');
is($status->GetStatusText(0), 'Build status check', 'Left status field still receives messages');
is($status->GetStatusText(1), $environment, 'Build status preserves the environment field');
$frame->SetStatusText('');

my $system_gray = Wx::SystemSettings::GetColour(Wx::wxSYS_COLOUR_BTNFACE());
for my $name (qw(panel_1 general_config_tab makefile_tab inno_container inno_setup_tab branding_tab)) {
    my $colour = $frame->{$name}->GetBackgroundColour;
    is_deeply([$colour->Red, $colour->Green, $colour->Blue],
        [$system_gray->Red, $system_gray->Green, $system_gray->Blue], "$name uses the system canvas color");
}
{
    my $old = File::Spec->catfile($dir, 'old-source.pl');
    my $new = File::Spec->catfile($dir, 'new-source.pl');
    my $saved_project = File::Spec->catfile($dir, 'discard-test.wxp');
    ok($frame->_write_text_file($_, "print 1;"), "write source fixture $_") for ($old, $new);
    $frame->_use_perl_script($old);
    {
        no warnings 'redefine';
        local *Wx::Dialog::ShowModal = sub {
            my ($dialog) = @_;
            is($dialog->GetTitle, 'Resources', 'opens Resources help');
            my $help = join "\n", map { $_->GetLabel }
                grep { $_->isa('Wx::StaticText') } $dialog->GetChildren;
            like($help, qr/share\/ folder automatically.*only\s+extra files/s, 'explains the implicit share folder and the list');
            like($help, qr/pp --addfile.*PAR::read_file.*temporary file/s, 'explains how resources are embedded and read');
            return Wx::wxID_CANCEL();
        };
        $frame->edit_resources;
    }
    ok($frame->_save_project_to_path($saved_project), 'save the existing project');
    my $before = $frame->_read_text_file($saved_project);
    $frame->{iss_app_version}->SetValue('9.8.7');
    no warnings 'redefine';
    local *MyFrame::_choose_perl_script = sub { return $new };
    my $modal = Wx::Dialog->can('ShowModal');
    my $choice = Wx::wxID_CANCEL();
    my $ended;
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        return Wx::wxID_OK() if $dialog->GetTitle ne 'Unsaved Project';
        my $timer = Wx::Timer->new($dialog);
        my $timeout = Wx::Timer->new($dialog);
        Wx::Event::EVT_TIMER($dialog, $timer, sub {
            my $button = $dialog->FindWindow($choice);
            my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $choice);
            $click->SetEventObject($button);
            $button->GetEventHandler->ProcessEvent($click);
        });
        Wx::Event::EVT_TIMER($dialog, $timeout, sub { $dialog->EndModal(Wx::wxID_ABORT()); });
        $timer->Start(25, 1);
        $timeout->Start(1500, 1);
        my $result = $modal->($dialog);
        $timer->Stop;
        $timeout->Stop;
        $ended = ($result == $choice);
        return $result;
    };
    $frame->start_new_project;
    ok($ended, 'Cancel dismisses the unsaved-project dialog');
    is($frame->{perl_script_path}->GetValue, $old, 'Cancel keeps the old project open');
    $choice = Wx::wxID_NO();
    $frame->start_new_project;
    ok($ended, 'Discard dismisses the unsaved-project dialog');
    is($frame->{perl_script_path}->GetValue, $new, 'Discard starts the requested new project');
    is($frame->_read_text_file($saved_project), $before, 'Discard leaves the old project file unchanged');
    $frame->_reset_project;
}

my $startup_log_height = check_package_layout('First paint');
ok(!$frame->{package_build_through}->IsEnabled, 'An unverified project cannot build through installer');
like($frame->{packaging_summary}->GetLabel, qr/Select a Perl source/, 'Dashboard tells the user how to start');
for my $name (qw(package_test_source package_build package_test_exe package_zip package_installer
                 package_test_installer package_output_folder package_build_through)) {
    ok($frame->{$name}->GetToolTip->GetTip, "$name describes its action");
}
my ($project_left) = $frame->{project_new}->GetPositionXY;
cmp_ok($project_left, '<=', 24, 'Package Application icons begin at the left margin');
if (my $path = $ENV{MARTHA_LAYOUT_SCREENSHOT}) {
    $frame->Raise;
    $frame->Update;
    $app->Yield;
    my ($x, $y) = $frame->GetScreenPositionXY;
    my ($w, $h) = $frame->GetSizeWH;
    my $bitmap = Wx::Bitmap->new($w, $h);
    {
        my $memory = Wx::MemoryDC->new;
        $memory->SelectObject($bitmap);
        ok($memory->Blit(0, 0, $w, $h, Wx::ScreenDC->new, $x, $y),
            'capture the initial Windows frame');
    }
    ok($bitmap->SaveFile($path, Wx::wxBITMAP_TYPE_PNG()), 'save initial layout screenshot');
}
my $layout_source=File::Spec->catfile($dir,'layout-source.pl');
$frame->_write_text_file($layout_source,'print 1;');
$frame->_use_perl_script($layout_source);
$frame->{notebook_1}->SetSelection(1);
$app->Yield;
my $makefile_tab = $frame->{makefile_tab};
my ($tab_left, $tab_top) = $makefile_tab->GetScreenPositionXY;
my ($tab_width, $tab_height) = $makefile_tab->GetClientSizeWH;
my $dependency_right = $tab_left;
for my $row ([qw(review_dependencies_button force_modules_button)],
        [qw(button_3 find_dlls_button shared_libraries_button resources_button save_makefile_button)]) {
    my $previous_right = $dependency_right;
    for my $name (@$row) {
        my $button = $frame->{$name};
        my ($left, $top) = $button->GetScreenPositionXY;
        my ($width, $height) = $button->GetSizeWH;
        ok($button->IsShown && $left >= $previous_right && $top >= $tab_top
            && $left + $width <= $tab_left + $tab_width && $top + $height <= $tab_top + $tab_height,
            "Makefile shows " . ($button->GetLabel || $button->GetName) . " in toolbar order and within the tab");
        $previous_right = $left + $width;
    }
    $dependency_right = $previous_right if $row->[0] eq 'review_dependencies_button';
}
my (undef, $find_dlls_top) = $frame->{find_dlls_button}->GetPositionXY;
for my $name (qw(shared_libraries_button resources_button button_3 save_makefile_button)) {
    my (undef, $top) = $frame->{$name}->GetPositionXY;
    is($top, $find_dlls_top, "$name shares the Makefile row");
}
my $menu_bar = $frame->GetMenuBar;
my $help_menu = $menu_bar->GetMenu($menu_bar->FindMenu('Help'));
{
    no warnings 'redefine';
    my $url;
    local *Wx::LaunchDefaultBrowser = sub { $url = shift; return 1; };
    my $docs = $help_menu->FindItem('Online Documentation');
    isnt($docs, Wx::wxNOT_FOUND(), 'Help offers Online Documentation');
    my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_MENU_SELECTED(), $docs);
    $click->SetEventObject($menu_bar);
    $frame->GetEventHandler->ProcessEvent($click);
    is($url, 'https://github.com/The-Perl-Cottage-Guild/Martha/blob/master/docs/wiki/Home.md',
        'Online Documentation opens the Martha wiki home in the browser');
}
ok($help_menu->FindItem('Copy All Output') == Wx::wxNOT_FOUND(), 'Help omits Copy All Output');
is($frame->{copy_output_button}->GetLabel, 'Copy Output', 'Makefile shares the Copy Output name');
ok($frame->{copy_output_button}->GetBitmap->IsOk, 'Makefile Copy Output has an icon');
is($frame->{package_test_exe}->GetLabel, 'Run EXE', 'The dashboard labels Run EXE');
is($frame->{package_test_source}->GetLabel, 'Run Perl Source', 'Source action is labelled');
is($frame->{package_zip}->GetLabel, 'Create ZIP', 'ZIP action is labelled');
is($frame->{package_build_through}->GetLabel, 'Package App', 'Packaging pipeline is labelled');
my ($action_width) = $frame->{package_build}->GetSizeWH;
for my $name (qw(package_test_source package_test_exe package_zip package_installer
                 package_test_installer package_output_folder package_build_through)) {
    my ($width) = $frame->{$name}->GetSizeWH;
    is($width, $action_width, "$name has the common dashboard button width");
}

{
    no warnings 'redefine';
    my $copy = $frame->{package_copy_output};
    my $copied;
    local *MyFrame::_copy_text = sub { $copied = MyFrame::_versioned_output($_[1]); };
    $frame->_append_io("[build] Copy Output fixture\n");
    my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $copy->GetId);
    $click->SetEventObject($copy);
    $copy->GetEventHandler->ProcessEvent($click);
    is($copy->GetLabel, 'Copy Output', 'Package Application has Copy Output');
    is($copied, $frame->{package_output}->GetValue, 'Copy Output copies the whole Package Application log');
    like($copied, qr/\AMartha \S+\r?\n.*Copy Output fixture/s, 'copied log includes version and build message');
}
my (undef, $copy_top) = $frame->{copy_output_button}->GetPositionXY;
for my $name (qw(button_1 button_2 button_5)) {
    my (undef, $top) = $frame->{$name}->GetPositionXY;
    cmp_ok(abs($top - $copy_top), '<=', 2, "$name shares the Copy All Output row");
}
my (undef, $source_top) = $frame->{makefile_source_summary}->GetPositionXY;
my ($generate_left) = $frame->{button_3}->GetPositionXY;
my ($find_left) = $frame->{find_dlls_button}->GetPositionXY;
ok($generate_left < $find_left, 'Generate is the first action in the Makefile group');
ok($frame->{button_3}->GetBitmap->IsOk, 'Generate shows an icon alongside its label');
my $icon_right = 0;
for my $name (qw(button_3 save_makefile_button load_makefile button_1 button_2 button_5)) {
    my $text = $frame->{$name};
    my $button = $frame->{_makefile_shortcuts}{$name};
    my $action = $button->GetName;
    if ($name eq 'load_makefile') {
        ok(!$text && !$frame->{button_4}, 'Load is only available in the icon row');
    } else {
        ok(length($text->GetLabel), "$action retains its text button");
        is($button->IsEnabled, $text->IsEnabled, "$action shortcut mirrors enabled state");
    }
    ok($button->GetBitmap->IsOk, "$action shortcut displays an icon");
    is($button->GetLabel, '', "$action shortcut has no visible label");
    like($button->GetToolTip->GetTip, qr/^\Q$action\E: .+/, "$action explains the action in its tooltip");
    my ($left, $top) = $button->GetPositionXY;
    my ($width, $height) = $button->GetSizeWH;
    ok($height >= 40 && $top + $height <= $source_top && $left >= $icon_right,
        "$action shortcut is in the top row");
    $icon_right = $left + $width;
}
{
    no warnings 'redefine';
    my $opened = 0;
    local *MyFrame::load_makefile_file = sub { $opened++ };
    my $load = $frame->{_makefile_shortcuts}{load_makefile};
    my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_BUTTON_CLICKED(), $load->GetId);
    $click->SetEventObject($load);
    $frame->GetEventHandler->ProcessEvent($click);
    is($opened, 1, 'File-open icon invokes the existing Makefile picker');
}
my ($makefile_icon_left) = $frame->{_makefile_shortcuts}{button_3}->GetPositionXY;
cmp_ok($makefile_icon_left, '<=', 24, 'Makefile shortcuts begin at the left margin');
ok(!$frame->{save_makefile_button}->IsEnabled, 'Save waits for generated text');
my $hint = $frame->{makefile_next_step};
like($hint->GetLabel, qr/Generate or load a Makefile/, 'Source project explains Makefile generation');
{
    local $frame->{_pending_makefile} = 'generated text';
    $frame->_refresh_run_makefile_button_state;
    like($hint->GetLabel, qr/Edit or save/, 'Generated Makefile explains how to enable Run');
    ok($frame->{_makefile_shortcuts}{save_makefile_button}->IsEnabled, 'Generate enables the Save shortcut');
}
{
    local $frame->{_makefile_saved_path} = $project;
    ok($frame->_write_text_file($project, 'saved text'), 'Create a saved Makefile fixture');
    $frame->_refresh_run_makefile_button_state;
    like($hint->GetLabel, qr/Run the saved Makefile/, 'Saved Makefile explains how to enable Test EXE');
    ok($frame->{_makefile_shortcuts}{button_2}->IsEnabled, 'Saved Makefile enables the Run shortcut');
    unlink $project;
}
$frame->_refresh_run_makefile_button_state;
$frame->{notebook_1}->SetSelection(0);
check_package_layout('After switching tabs');
my ($original_w, $original_h) = $frame->GetSizeWH;
$frame->SetSize(Wx::Size->new($original_w - 80, $original_h - 40));
my $compact_log_height = check_package_layout('After resizing');
cmp_ok($compact_log_height, '<', $startup_log_height, 'output pane resizes with the frame');
$frame->SetSize(Wx::Size->new($original_w, $original_h));
$app->Yield;

sub set_publisher {
    my ($name) = @_;
    no warnings 'redefine';
    local *Wx::Dialog::ShowModal = sub {
        my ($dialog) = @_;
        is($dialog->GetTitle, 'Preferences', 'global preferences dialog');
        my @fields = grep { $_->isa('Wx::TextCtrl') } $dialog->GetChildren;
        is(scalar @fields, 3, 'publisher is the third preferences field');
        $fields[2]->SetValue($name);
        return Wx::wxID_OK();
    };
    $frame->show_preferences(undef);
}

sub set_verbose_output {
    my ($checkbox, $enabled) = @_;
    $checkbox->SetValue($enabled);
    my $click = Wx::CommandEvent->new(Wx::wxEVT_COMMAND_CHECKBOX_CLICKED(), $checkbox->GetId);
    $click->SetEventObject($checkbox);
    $checkbox->GetEventHandler->ProcessEvent($click);
}

my $release = App::Martha::release_label();
for my $pane (qw(txt_cmd_io package_output)) {
    like($frame->{$pane}->GetValue, qr/\A\Q$release\E\r?\n/, "$pane includes the exact Martha release");
}
my $package_verbose = $frame->{verbose_output};
my $makefile_verbose = $frame->{makefile_verbose_output};
is($makefile_verbose->GetLabel, 'Verbose output', 'Makefile offers Verbose output');
ok(!$package_verbose->GetValue && !$makefile_verbose->GetValue, 'verbose output starts off on both tabs');
my $fixture = "$release\nVersioned fixture";
is(MyFrame::_versioned_output($fixture), $fixture, 'copying versioned text does not repeat the header');
$frame->_diagnostic('Silent fixture');
unlike($frame->{txt_cmd_io}->GetValue, qr/Silent fixture/, 'diagnostics are quiet by default');
set_verbose_output($package_verbose, 1);
ok($makefile_verbose->GetValue, 'turning verbose output on in Package Application updates Makefile');
is(MyFrame::_preferences_config()->Read('VerboseDiagnostics', '0'), '1', 'verbose preference is saved');
$frame->_diagnostic('Detailed fixture', path => 'C:/Perl/bin/perl.exe');
like($frame->{txt_cmd_io}->GetValue, qr/\[diagnostics \Q$release\E [^]]+\] Detailed fixture \{"file":"publisher-check\.pl","handler":"main","line":\d+,"path":"C:\/Perl\/bin\/perl\.exe"\}/,
    'verbose diagnostic includes version, time, event and detail');
like($frame->{package_output}->GetValue, qr/Detailed fixture/, 'verbose output reaches the main output box too');
set_verbose_output($makefile_verbose, 0);
ok(!$package_verbose->GetValue, 'turning verbose output off in Makefile updates Package Application');
is(MyFrame::_preferences_config()->Read('VerboseDiagnostics', '1'), '0', 'turning off verbose output is saved');
$frame->_diagnostic('Disabled fixture');
unlike($frame->{txt_cmd_io}->GetValue, qr/Disabled fixture/, 'turning off verbose diagnostics takes effect immediately');

set_publisher('Default Publisher');
is(($frame->_collect_iss_values)[3], 'Default Publisher', 'initial project inherits publisher');
is($frame->_project_state_hash->{iss_fields}{app_publisher}, '', 'global choice stays outside the project');
$frame->{iss_app_publisher}->SetValue('Project Publisher');
my $saved = encode_json($frame->_project_state_hash);
is(($frame->_collect_iss_values)[3], 'Project Publisher', 'project override takes precedence');
$frame->_reset_project;
is(($frame->_collect_iss_values)[3], 'Default Publisher', 'new project inherits default again');
$frame->_apply_project_state(decode_json($saved), $project);
is(($frame->_collect_iss_values)[3], 'Project Publisher', 'existing project restores override');
set_publisher('Updated Publisher');
is(($frame->_collect_iss_values)[3], 'Project Publisher', 'global edits preserve project override');
$frame->{iss_app_publisher}->SetValue('');
is(($frame->_collect_iss_values)[3], 'Updated Publisher', 'clearing override restores inheritance');
set_publisher('');
is(($frame->_collect_iss_values)[3], '', 'global publisher can be cleared');
$frame->_use_perl_script(File::Spec->rel2abs('share/roundtrip/app.pl'));
set_publisher('Installer Default');
$frame->{notebook_1}->SetSelection(2);
$frame->generate_iss_preview(undef);
like($frame->_iss_preview_text, qr/^#define MyAppPublisher "Installer Default"$/m, 'generated script contains global publisher');
$frame->{iss_app_publisher}->SetValue('Installer Override');
$frame->generate_iss_preview(undef);
like($frame->_iss_preview_text, qr/^#define MyAppPublisher "Installer Override"$/m, 'generated script contains project publisher');
my $appid = $frame->{iss_appid}->GetValue;
ok(length $appid, 'preview assigns an installer ID');
$frame->{iss_app_version}->SetValue('1.1.0');
{
    no warnings 'redefine';
    my $warned;
    local *MyFrame::_message_box = sub {
        $warned = $_[0];
        return Wx::wxNO();
    };
    $frame->compile_iss_file(undef);
    like($warned, qr/script version is 1\.0\.0.*project version is 1\.1\.0/, 'warns before compiling stale version');
}
$frame->generate_iss_preview(undef);
is($frame->{iss_appid}->GetValue, $appid, 'version bump keeps installer identity');
like($frame->_iss_preview_text, qr/^OutputBaseFilename=app-1\.1\.0-setup$/m, 'versioned setup filename advances');

my $source = File::Spec->catfile($dir, 'source.pl');
ok($frame->_write_text_file($source, 'print qq(source started\\n);'), 'write source test');
$frame->_use_perl_script($source);
$frame->_test_project_source();
my $deadline = time + 30;
while (time < $deadline && $frame->{package_output}->GetValue !~ /\[source done\]/) {
    $frame->_drain_worker_queue();
    select undef, undef, undef, 0.1;
}
like($frame->{package_output}->GetValue, qr/source started.*\[source done\] exit_code=0/s,
    'Package Application captures source output and status');

my $dist = $frame->_configured_dist_path();
my $exe = $frame->_built_exe_path();
make_path($dist);
my $packed_payload = "MZ" . ("\0" x 58) . pack('V', 64) . "PE\0\0"
    . ("\0" x 88) . pack('v', 2) . 'known packed payload';
ok($frame->_write_text_file($exe, $packed_payload), 'write stand-in for EXE from make');
ok($frame->_write_text_file(File::Spec->catfile($dist, 'stale.txt'), 'stale'), 'write unrelated dist file');
$frame->{_built_inputs} = $frame->_packaging_source_digest();
$frame->{_built_stamp} = MyFrame::_output_stamp($exe);
$frame->{_built_hash} = MyFrame::_output_digest($exe);
$frame->{_makefile_saved_path} = File::Spec->catfile($dir, 'zip-fixture.mk');
$frame->_write_text_file($frame->{_makefile_saved_path}, 'fixture recipe') or die $!;
$frame->{_built_recipe} = $frame->_build_recipe_digest;
$frame->_mark_makefile_run_complete(0);
$frame->_export_portable_zip();
my $zip = Archive::Zip->new();
my $name = $frame->_configured_exe_name();
(my $base = $name) =~ s/\.exe\z//i;
my $zip_path = File::Spec->catfile($frame->_configured_release_path(), "$base-1.1.0-portable.zip");
is($zip->read($zip_path), Archive::Zip::AZ_OK(), 'portable ZIP can be opened');
is_deeply([$zip->memberNames], [$name], 'portable ZIP contains only the built EXE');
is($zip->contents($name), $packed_payload, 'portable ZIP preserves the built EXE bytes');
$frame->_export_portable_zip();
my $second_path = File::Spec->catfile($frame->_configured_release_path(), "$base-1.1.0-portable-2.zip");
ok(-f $zip_path && -f $second_path, 'a repeated ZIP export advances its filename and preserves the first');
{
    require App::Martha::DiskSpace;
    my $actual = App::Martha::DiskSpace::available($dir);
    ok(defined($actual) && $actual > 0, 'Read available space through the Windows volume API');
    no warnings 'redefine';
    local *App::Martha::DiskSpace::available = sub { 128 * 1024 ** 2 };
    $frame->_warn_about_disk_space('fixture', ['temporary files', $dir]);
    like($frame->{package_output}->GetValue, qr/Low disk space for temporary files.*128\.0 MiB free/,
        'ordinary output warns about low space and names the affected folder');
}

done_testing;
$frame->Destroy;
