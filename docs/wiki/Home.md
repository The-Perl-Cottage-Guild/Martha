# Martha

Martha packages wxPerl applications for Windows. Start from a native
Strawberry Perl installation with working wxPerl. Both the regular and PDL
editions of the [community portable builds](https://github.com/oodler577/Perl-Dist-Strawberry/wiki/Portable-wxPerl-build-and-release)
can be registered as named environments. PGDEM remains optional.

## Install the test build

Open the intended Strawberry Perl shell and run:

    perl -S cpanm --verbose https://raw.githubusercontent.com/The-Perl-Cottage-Guild/Martha/test-download-0.005_43/releases/App-Martha-0.005_43.tar.gz
    martha

The test archive installs the PAR tools automatically. Install [Inno Setup](https://jrsoftware.org/isdl.php)
separately if you want to build installers. Martha can use the installed
compiler automatically, or you can choose its ISCC.exe under **Config →
Preferences**.

## Using wxGlade on Windows

Use wxGlade to design a window and generate Perl, then use Martha to package
the application. If you already have a Perl program, you can skip the designer.

- **[Install wxGlade 1.1.1 for Windows x64](https://github.com/oodler577/wxGlade/releases/download/v1.1.1-win.1/wxGlade-1.1.1-win64-setup.exe)** for the current user. Open **wxGlade** from the Start menu or choose the optional desktop shortcut during setup.
- **[Download the portable ZIP](https://github.com/oodler577/wxGlade/releases/download/v1.1.1-win.1/wxGlade-1.1.1-win64-portable.zip)** to run without installing. Extract the whole folder and open `wxgladew.exe`. Use `wxglade.exe` for command-line generation.

The [community Windows build](https://github.com/oodler577/wxGlade/releases/tag/v1.1.1-win.1) bundles Python 3.10.11 and wxPython 4.2.1.
You don't need to install Python separately. Your generated application still
uses Strawberry Perl with Wx. The downloads are unsigned and Python 3.10 has
reached end of life. Use trusted projects and check the [SHA-256 sums](https://github.com/oodler577/wxGlade/releases/download/v1.1.1-win.1/SHA256SUMS.txt).

### From a design to a Windows executable

1. In wxGlade, save the design as a `.wxg` file, select **Perl** for the
   output language and choose **Generate Code**.
2. In Martha, choose **File → Import Project Source**. For a single script,
   select its `.pl` file. If the program uses separate modules or resources,
   import the folder and select the Perl script that starts the application.
3. Choose **Run Perl Source**, check the window and then choose **Build EXE**.
   Reopen the saved `.wxp` project for later builds. If you imported a copy,
   make sure wxGlade regenerates the Perl files in the copy Martha builds.

Try the [wxGlade round-trip example](../../README.md#try-a-wxglade-round-trip)
with `martha --example roundtrip`. Edit `demo.wxg` in the designer, regenerate
`DemoFrame.pm` and run `app.pl`. The button handler lives in `app.pl`, so
regenerating the frame leaves your handler intact.

## Set up Perl and package an application

1. Open **Config → Perl Environments**. Choose **Add**, browse to
   the other installation's perl.exe, and give it a name. Use **Verify**
   to see the Perl, wxPerl, PDL, make, and packaging tools Martha found.
2. Use **Save and Use**, then select the active environment from
   **Package Application**. The bottom status bar shows the active environment
   by name, including **Current Strawberry Perl** when using Martha's own Perl.
3. Under **Start up Behavior**, choose **Hide console** (the default) or
   **Show console**. Their default output folders are distinct.
   Each remembers which environment you selected.
4. Use **Run Perl Source**, then **Build EXE**. Test the executable before
   creating a ZIP or an installer. The bottom-right progress bar shows when
   Martha is finding DLLs or building the EXE. On the **Makefile** tab, you
   can inspect generated commands or edit your own Makefile.
5. Use **Choose DLLs** on a named Perl environment to reuse DLLs from
   that installation. Use **Makefile → Shared Libraries** for a project's
   own DLLs. The scan output identifies where each inclusion came from.

## Build through the installer

Use the stage buttons on **Package Application** to test the source, build and
test the EXE, and then build and test the installer. The text beside each
button explains its state. The status bar shows the current operation across
tabs. Save the project to keep the verified workflow.

The packaging workflow is placed directly below the
project icon toolbar and above the project settings. **Rebuild All** is available with a selected source and guides you through any
missing configuration. It checks dependencies, finds DLLs, prepares the Makefile,
builds a fresh EXE, and compiles a fresh reviewed installer even if the artifacts were current. Martha reuses an unchanged
Makefile and asks before overwriting a changed recipe. Choose **Always overwrite
generated Makefiles** in the overwrite dialog, or change the preference in
Config > Preferences. The two overwrite choices apply to the open project and are saved with its .wxp. **Up to date** identifies a verified existing artifact.

Generated interactive installers can offer **Launch** on the Finish page.
The recipient selects it to open the installed application. Silent
installations skip the launch.

## Import source and review dependencies

Use the import button next to **Open Project**, or choose
**File → Import Project Source**. **Browse Folder…** copies a local source
tree into a new project folder. **Browse Archive…** opens local ZIP or
gzip-compressed tar archives. You can also paste an HTTPS archive link or
SourceForge SVN page.

The default projects folder is **Documents/wxPerl**. Change it in Preferences
if needed. Import shows the current step and saves a .wxp named after the
project folder. You can edit the project filename before starting.
**File → Recent Projects** lists up to six opened, saved, or imported projects.

In **Review Dependencies**, **Found** means the installed module satisfies the
project's requirements. Turn on **Reinstall checked dependencies** to select
any of those modules for reinstall.

## Collect diagnostics

Use **Copy Output** on **Package Application** or **Copy Output** on
**Makefile** to include the exact Martha version with the log. Turn on
**Verbose output** on either tab to record tool paths, timestamps, DLL checks,
and worker results. Both checkboxes reflect the same saved preference, which
starts off. Repeat the action before copying the updated output.

## Move a project

Keep the .wxp alongside the project files. Martha saves paths relative to that
folder where possible. Copy the folder to the new machine, open the .wxp,
and select a compatible local Perl if its previous profile is unavailable.
Restoring a path to a different Perl or missing DLL is an explicit choice.
Review and regenerate Makefiles and installer scripts for the new location.
Existing custom files stay in place until you choose to save over them.
The WXP schema 9 saves per-project overwrite choices and records both startup modes' relative paths and review state.
A moved project must review its previously external output destinations.

## Preserve build outputs

Newly generated Makefiles use a private candidate folder and publish only
after validation. Both bare `gmake -f Martha.mk` and the explicit `all` goal
build the executable; the installed Martha finalizer is required. The
`clean` target no longer deletes unrelated files. Regenerate older Martha
Makefiles before running them. Edited or custom Makefiles run only with
manual acknowledgement and do not produce a verified packaging result.

Generated installer scripts also compile into a private release folder.
Only the fresh expected installer for the verified EXE is promoted; a
failed compile does not replace the old installer. Custom scripts are
compiled manually and their output location is logged without certifying
them for Test Installer. Generated scripts use cooperative close behavior
instead of forced termination by executable filename.

For editor choices and examples, see the [README](../../README.md). For the
release history, see [Changes](../../Changes).

## Inspect dependency provenance

Open **Config > Dependency Provenance** to review what Martha found, which
file or option requested it, and where it resolved. Native DLL entries
distinguish files found by the packaging scanner from import links confirmed
by the selected toolchain. Save the project to preserve the reports. Verbose
output also includes the free space measured for the temporary and output
folders. Low-space warnings appear even with verbose output disabled.

## Experimental command-line packaging

From the chosen native Strawberry Perl shell, with wxPerl and Inno Setup ready:

    martha build "C:\Projects\Hello Desktop"
    martha build app.pl --target exe --app-version 1.2.3 --zip --verbose
    martha build project.wxp
    martha plan "C:\Projects\Hello Desktop" --entry hello-desktop.pl

The default build endpoint is the installer; the EXE is built first. Use
`--target exe` for just the EXE and `--zip` for an additional portable archive.
The command writes a normal .wxp, creates managed recipes using the same
Martha GUI handlers, and reports the result as JSON on stdout. Output and
diagnostics are sent to stderr and retained in the saved project. A
nonzero exit indicates failure. It never runs an EXE or installs the output.
Copy an installed script into a writable project folder first. Use
`--entry` to choose between multiple entry scripts in a directory.
The batch adapter uses wxPerl on a Windows desktop session, not a separate
headless packager. The `plan` command only selects inputs and can run without Wx
from the source checkout on other platforms; it does not resolve dependencies.

Optional `--icon`, `--welcome-image`, and `--header-image` accept selected
artwork. PNG/JPEG inputs can become multi-size ICOs (fit with transparency),
and JPEG wizard artwork becomes PNG. The original remains unchanged. The
application EXE icon uses the bundled, verified rcedit 2.0.0 tool; PNG wizard images require
Inno Setup 6.5.2+. Omit these switches to use normal defaults. Missing modules,
custom recipes or conflicting files require review in the GUI. Use
`--force-module Module::Name` for known dynamic loads; it is repeatable.

The [extended applications](https://github.com/The-Perl-Cottage-Guild/Martha/tree/master/xt/applications)
and [acceptance notes](https://github.com/The-Perl-Cottage-Guild/Martha/blob/master/qa/acceptance-039.md)
describe the native CI path, sample applications and remaining qualification.
The examples archive is separate from the CPAN distribution.

## Development release 0.005_43

Rebuild All always generates current build recipes and produces fresh EXE
and installer artifacts, including when settings have not changed. Unchanged
recipe bytes need no overwrite prompt. Always-overwrite consent is per-project,
off by default; save the .wxp to retain it. Hand-edited scripts still require
review. The Application version +1 button increments its final numeric field
without requiring semantic versioning. The bundled rcedit tool applies an EXE
file icon offline. The running wxPerl frame may need its own SetIcon/SetIcons
call in application code. The CLI equivalent is `martha build PROJECT.wxp --rebuild`.

## Development release 0.005_42

Installer scripts use current project settings and the Makefile-style
overwrite review. New files save to the project installer folder; identical
files are reused. The independent always-overwrite preference is off by
default and never silently replaces external edits. Explicitly choose
Custom Script on the Installer tab to build a custom preview. The selected
launch and branding options are applied when generating the managed script.
Package App regenerates older Makefiles and applies current branding without a separate
Generate or Update Preview step. The first application-icon build offers a verified
rcedit download and continues without restarting.
The packer also explicitly includes UNIVERSAL when established by the
dependency probe. See qa/acceptance-post-041.md for qualification limits.

## Development release 0.005_41

Missing EXEs are identified without diagnostic warnings; Makefile review
explains source-fingerprint-only changes. See qa/acceptance-041.md for
test results and remaining compatibility limits.

## Development release 0.005_40

Installer compilation accepts the normal Program Files (x86) path by
passing literal arguments to ISCC and recording both output streams.
Play offers to run the Perl source when no verified executable is present.
Run EXE continues to require artifact verification or an explicit build.
See the [native acceptance checkpoint](https://github.com/The-Perl-Cottage-Guild/Martha/blob/master/qa/acceptance-040.md).

## Development release 0.005_39

Identical DLL copies are recognized by their SHA-256 hashes; genuinely
different libraries of the same name still require review. The Makefile
recovery prompt offers to recheck and build or review the Makefile. Installer
action buttons use consistent widths. Windows qualification exercises the
GUI handlers through both the desktop and experimental batch adapter.

## Development release 0.005_38

Package Application remains available at startup. Select a Perl source or open
or import a project to make more controls available. The Makefile tab requires
a usable source or existing recipe. A project directory enables Inno Setup and
Branding before the EXE is built. Disabled tabs remain visible with an
unavailable label. Missing requirements are explained on the dashboard or
installer page.

Choose artwork early, preview an existing or inherited icon, and convert an
image in a writable project folder. The desktop artwork row follows the desktop
shortcut task checkbox. Blank artwork overrides inherit the application icon;
legacy desktop icon values of zero are repaired when opened and saved.
Both Finish-page launch choices default on for new projects and older
projects without the preference. A deliberate saved choice is retained.

The installer preview and build actions follow the active project and
artifacts. Changing branding invalidates the relevant build or installer.
Output remains available during work, while conflicting actions are disabled.

## Development release 0.005_37
Existing project files with JSON true/false installer preview flags now reopen
without manual edits. Future saves validate the serialized project before
replacing the existing file. All _36 ICO controls remain available.

## Development release 0.005_36
Use Inno Setup → Branding → Convert to ICO next to any of the four icon fields.
Select a PNG, JPEG or BMP, choose fit or crop, and confirm the preview.
The original image remains unchanged. Browse continues to accept existing ICOs.
This release also corrects Windows path assertions that blocked installation of _35.

## Development release 0.005_35

This development build offers the choice of importing a local source
folder in place or making a working copy. In-place import does not give
Martha permission to delete the source folder. Preserve a backup of your
original work and use a copy for acceptance testing.

The packaging dashboard checks source, environment, startup behavior, recipe
and artifact identity before proceeding. Generated recipes can be refreshed;
custom recipes and installer scripts require explicit ownership decisions.
Rebuild All does not automatically run the resulting application or installer.
Stop after this step prevents the remaining stages from starting; it is not
an immediate process kill.

The dependency graph reports reachable Perl modules and discovered native
imports. Static discovery cannot guarantee discovery of runtime-loaded
plugins. Review unresolved or ambiguous DLLs. Verbose output is synchronized
and redacts recognized credentials, but inspect diagnostics before sharing:
arbitrary program output may still contain private information.

For a new project, the Finish page offers to run the installed application
and checks that choice by default. Existing explicit choices are retained.
Branding changes invalidate the relevant artifact; ordinary images can be
converted to project-local multi-size ICO files. Native wizard appearance and
actual executable icon extraction still require Windows qualification.

### Quick Package

Use the gold lightning-bolt Quick Package toolbar button or File > Quick Package to import into a named project, check dependencies, optionally run the source, and build the EXE, installer and optional portable ZIP. A new copy is the default; the original source is preserved. Successful packaging returns to the dashboard without a completion dialog. Open Output Folder offers exact available EXE, ZIP and installer paths, identifying earlier outputs. Use Quick Package again to package another application.

Quick Package copies a selected script’s containing folder by default. Default application icons and BMP installer artwork are bundled; use Branding to preview, override or restore them. Quick Package failures show the stage and reason with retry and copy-diagnostics actions.


### Classic controls and activity LEDs

Martha uses classic native Windows control relief in its own process. Buttons,
fields, lists, notebook tabs and dialogs retain native input and focus handling.
The OS theme and packaged applications are not changed. The muted gold frame
remains. The shared LED cluster has a fine bezel: steady green is ready, green
alternating with amber is progress, steady amber is waiting/checking, and red
is failure. No intentional all-dark phase.
