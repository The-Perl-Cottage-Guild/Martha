# App::Martha

Run `martha` in a wxPerl-enabled Strawberry Perl environment to open the Windows packaging helper. The existing File menu opens or saves a Martha packaging project. A wxGlade design is a separate file.

See [Martha’s design philosophy](DESIGN_PHILOSOPHY.md) for the principles behind the workflow and guidance for contributors.

Martha installs App::Pvim 0.1.18 or newer as a dependency. Run `pvim file.pl` in the same Strawberry Perl shell to edit a source file.

Under **Config → Optional Tools**, install Kephra into Martha's Strawberry
Perl. Use **Refresh** if you installed it with `cpanm Kephra` yourself.
Choose Notepad, PVim, Kephra, or an executable under **Config → Preferences →
Default text editor**. That choice applies to **Edit Source**, **Edit Makefile**,
and **Edit Script** across projects. Save in the editor before building.

Martha enables project-specific controls when the working project supplies their
prerequisites. Import or select a source to begin. Branding can be configured
as soon as the project folder is available. A built EXE and a valid selected
Inno Setup compiler are required for managed installer compilation. Blank icon
overrides inherit the application icon.

## Install the Windows test build

Use the [test tarball and environment setup instructions](https://github.com/The-Perl-Cottage-Guild/Martha/blob/master/docs/wiki/Home.md).
The CPAN-style tarball requires native Windows Strawberry Perl with wxPerl
already working. It installs the executable-packaging CPAN tools. Install
Inno Setup separately if you plan to compile installers.

## Package an application for Windows

Register additional Strawberry Perl installations under **Config → Perl
Environments**. On **Package Application**, choose the entry script, Perl
environment, and **Start up Behavior**. **Hide console** is the default.
**Show console** builds an EXE with a console and uses its own output folders.
The status bar reports
the active Perl. Named environments can carry reusable DLL selections. Use **Run Perl Source**, then **Build EXE**.
Normal **Run Perl Source** and **Run EXE** launches return immediately; Martha does not
monitor their exit. Use **File > Run with Output** when you need captured output and
an exit result. Packaging, dependency installation, and installer testing still wait
for their required results.
Martha runs the saved Makefile or generates one and asks where to save it.
After the EXE builds, test it, export a portable ZIP, or build the installer
from the same screen. The portable ZIP contains the packed EXE. Use
**Open Output Folder** to find the ZIP and installer.

For a new release, reopen the saved project, change the version, and rebuild.
Keep the existing installer AppId and scope. Check the version and output
filename on the Inno Setup tab before compiling a previously saved script.

A Martha project may start without a Perl script. **New Project** immediately
creates a named project folder and .wxp file; **Browse** can then select or
accept a pasted entry path. If it is outside the project, choose **Import
Script** (just the selected file), **Import Folder** (copy accompanying files
with their layout), or Cancel. No existing project files are overwritten.
**Import Project Source** also accepts a script, folder, supported archive or URL
as the first action and creates a new project automatically. The source file
picker handles scripts and archives together. Missing generated files are
saved at their established locations without a Save As prompt. The active project is shown in the window
title; an asterisk indicates unsaved settings.

The large **New Project**, **Open Project**, **Import Project Source**, and **Save Project** buttons use
the same actions as the File menu. **Play** runs a current build or offers to run the source. When reopening a
project with an existing EXE, you can choose which one to run.

For a wxPerl export with a generated frame, handwritten handler, and PNG, see
the [export example](share/export-example/README.md).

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
application EXE icon uses the bundled, checksum-verified rcedit tool; PNG wizard images require
Inno Setup 6.5.2+. Omit these switches to use normal defaults. Missing modules,
custom recipes or conflicting files require review in the GUI. Use
`--force-module Module::Name` for known dynamic loads; it is repeatable.

The [extended applications](https://github.com/The-Perl-Cottage-Guild/Martha/tree/master/xt/applications)
and [acceptance notes](https://github.com/The-Perl-Cottage-Guild/Martha/blob/master/qa/acceptance-039.md)
describe the native CI path, sample applications and remaining qualification.
The examples archive is separate from the CPAN distribution.

## Try a wxGlade round trip

To edit the sample on Windows, see [wxGlade 1.1.1 installer and portable ZIP](docs/wiki/Home.md#using-wxglade-on-windows). Both include the designer's Python runtime.

After installing Martha, create a working copy in a new directory:

```bat
perl -MApp::Martha -MWx -e "print qq(Perl: $^X\nMartha: $App::Martha::VERSION at $INC{'App/Martha.pm'}\nWx: $Wx::VERSION\n)"
martha --example roundtrip
cd roundtrip
perl app.pl
```

Click **Click me**. The status changes from **Ready** to **Button clicked**. Drag the window by its title bar. Close it with the title-bar **X** or **Alt+F4** to return to the same prompt.

| File | What to do with it |
| --- | --- |
| `demo.wxg` | Open it in wxGlade 1.1.1 to edit the layout and event names. |
| `DemoFrame.pm` | wxGlade writes the widgets and event bindings here each time you generate Perl. |
| `app.pl` | Run this file and edit its `RoundTrip::Frame` subclass for behavior. Its `on_click` overrides the generated stub. |

In wxGlade, select the button in the tree. Change its label to **Try it again** and its sizer border from **8** to **20**. Keep the event name `on_click`. Save the design and choose **Generate Code**. Run `perl app.pl` again from the example folder. The button moves and takes its new caption. Clicking it still updates the status.

For command-line generation with the Windows package, open Command Prompt in the folder containing `wxglade.exe`. Replace `C:\Projects\roundtrip` with your example folder.

```bat
wxglade.exe -g perl -o "C:\Projects\roundtrip\DemoFrame.pm" "C:\Projects\roundtrip\demo.wxg"
```

For a new event, name the handler in wxGlade and implement that method in the subclass in `app.pl`. The checked-in example includes the initial generated frame, so the first run only needs the selected Perl and Wx.

## Edit Martha's own interface

Open `wxglade-files/martha.wxg` from the source checkout in [wxGlade 1.1.1](docs/wiki/Home.md#using-wxglade-on-windows).
Keep **Overwrite existing sources** off and **Mark generated blocks** on.
Martha installs as `bin/martha`, and wxGlade writes the application as
`bin/martha.pl`. From the source checkout root, seed that output with the
current code before generating:

```bat
copy bin\martha bin\martha.pl
```

Change a widget in wxGlade, save the design, and choose **Generate Code**.
To review the changes, compare the generated file with `bin/martha`:

```bat
fc bin\martha bin\martha.pl
perl bin\martha.pl
```

After review, copy the generated file back to `bin/martha` and remove the
temporary `bin/martha.pl` before building the distribution. Track the design
and the reviewed Perl changes together.

Make layout and event-binding changes in wxGlade. Write behavior in a text
editor or with an AI assistant, outside the `# begin wxGlade` and
`# end wxGlade` blocks. Leave the event-handler marker lines in place and
write the handler body outside them. The same convention applies to the
example, where `app.pl` keeps the behavior in a separate file.

## Build and brand a Windows application

For a portable Strawberry Perl tree, launch its portableshell.bat and start
Martha from that prompt. The status bar shows the selected Perl and wxPerl.
**Config → Environment Details** shows the paths and PDL status. Install
PAR::Packer, App::PP::Autolink, and Wx::Perl::Packager in that same Perl if
Martha reports a missing packaging tool. Older projects with a saved PGDEM
selection can still use it. **Perl environment** on Package Application switches
back to the Perl running Martha.

Bundled neutral artwork is used when the application icon and wizard images
are blank. Set your artwork in **Branding**. Choose one application icon to
reuse it for Setup and both shortcuts. Clear an override field to inherit the
application icon. Preview shows effective artwork, and Restore Defaults clears
all artwork selections after confirmation. The running window icon remains
under the control of the source program.
The older project's **Application Icon** was used for Setup and the shortcuts.
It now loads into those three override fields. The application EXE icon
is a separate choice. The welcome and header previews show the artwork
scaled to a reference area. Actual dimensions depend on Windows display scaling
and the Inno Setup version. PNG wizard artwork requires Inno Setup 6.5.2 or newer. Use BMP with older compilers.

For application EXE icons, Martha bundles the pinned
[rcedit 2.0.0](https://github.com/electron/rcedit/releases/tag/v2.0.0) x64 tool
with its MIT license, verifies its SHA-256 checksum, and uses it offline in
both GUI and CLI builds. To use your own trusted copy, select its executable path in
Config > Preferences (or set the legacy MARTHA_RCEDIT override). Martha
updates a temporary PE launcher and preserves the packed archive.

**Quick Package** (gold lightning-bolt toolbar button or File menu) starts a fresh project from a script,
folder, or archive. It defaults to a new copy; choose the existing directory
only if you want to build in place. When selecting a script, the containing folder is copied by default to retain
resources and local modules. Uncheck the folder option to copy only the script. Name the project,
select the entry if needed, and resolve dependencies. Then choose **Run Perl
Source** (launches independently and immediately returns to the packaging choice) or **Package Now**.
The latter drives Rebuild All and, by default, creates a versioned portable ZIP.
Successful packaging returns to the existing dashboard without a modal dialog.
Use Run EXE, Open Output Folder, or Quick Package to continue. Open Output Folder
shows the exact available files; earlier outputs are labeled separately. If dependency
installation, build, or ZIP creation fails, the saved project remains available.

**Rebuild All** takes current settings all the way through the installer. It
always checks dependencies, scans DLLs, regenerates both recipes and builds
fresh EXE and installer candidates. Identical recipes need no overwrite.
It does not automatically launch applications, run installers or create ZIPs.
The CLI equivalent is `martha build PROJECT.wxp --rebuild`.
An old or edited Makefile is regenerated within this workflow and reviewed
before overwriting; use **Run Makefile** on the Makefile tab to deliberately
run a custom recipe. No manual Generate or Update Preview step is needed. The EXE icon is a
Windows file resource; the wxPerl frame title-bar icon is controlled by
application code (e.g. calling SetIcon or SetIcons on a Wx::Frame). Martha does
not change your Perl source. A +1 button increments the trailing digits of
Application version, with all text remaining editable.

Setup asks about running applications by default. Legacy projects that used
force close can keep their saved script for inspection, and compiling a script
that still contains the force-close command asks for confirmation.

## Report a build or runtime problem

Martha puts its exact version at the top of its output and includes it in
**Copy All Output**. Use `martha --version` to check it from the shell.
Turn on **Verbose output** above the log on **Package Application** to get
more detail from Martha, the build tools, cpanm, and Inno Setup. The checkbox
starts off and remembers your choice between launches. Repeat the action and
copy the output. Detailed entries include UTC times, commands, DLL paths,
and worker results.

## Import project source

Choose the **Import Project Source** toolbar button beside **Open Project**,
or use **File → Import Project Source…**. Use **Browse Folder…**
to select a local source directory, **Browse Archive…** to select a ZIP or
gzip-compressed tar archive, or paste an HTTPS archive link or SourceForge
SVN page. The projects folder defaults to **Documents/wxPerl** and can be
changed in **Config → Preferences**. Name the new working directory
and edit **Project file name (.wxp)** if you want a different filename.
Martha copies a local folder's contents and keeps its directory layout.
If an archive has one top-level directory, Martha opens it as the project.
The progress window shows the current step, elapsed time, and a cancel button.
Choose the program to package or select it later with **Open Perl Source**.

Martha saves the .wxp in the new folder and records the source location
and, for archives, the SHA-256 checksum. Use **Open Project** to reopen the
working copy offline. The source stays in place. Folder imports require the
projects folder to be outside the source and stop if they encounter links or
Windows redirected items. Build scripts and dependency installation are
separate actions.

**File → Recent Projects**, above **Exit**, shows the last six projects
you opened, saved, or imported. When exiting an unsaved project, **Save As**
saves the settings and **Defer** keeps the files on disk without saving them
as a Martha project. If Martha created the working folder through import,
**Delete Folder** asks for confirmation before removing the copy.

For imported projects, **Generate** uses the project root and includes its
local `lib/` in the module search path. It adds `share/` to the PAR payload
when present. The packaged application can read those files with
`PAR::read_file('share/filename')`. The generated build defaults to
`Martha.mk`, leaving the project's own Makefile available for upstream builds.

## Check project dependencies before packaging

After import, Martha checks the selected Perl and lists missing or incompatible
modules in the Makefile output. Use **Review Dependencies** to select modules
to install through that Perl's cpanm. Entries marked **Found** already satisfy
the project's requirements. Turn on **Reinstall checked dependencies** to
select any of those entries for reinstall. If a project needs PDL, Martha checks a
small calculation and requires a working PDL before offering its add-ons.
For a missing or broken PDL base, open Martha from a working Strawberry Perl
PDL shell and recheck the project. The dependency report combines release
metadata with literal imports, so runtime-loaded plugins may need separate review.

Use **Force Include Modules** for Perl modules loaded by name at runtime or
missed by discovery. Add module names or select a preset. **Review Dependencies**
checks those choices against the selected Perl before **Generate** packages
them.

## Generate, edit, and run a Makefile

- **Find DLLs** scans the project and shows the discovered DLLs in the build log
  and in **Shared Libraries**. It leaves the Makefile on disk as it was.
- **Shared Libraries** also lets you add or remove explicitly included DLLs,
  such as libraries loaded by a plugin at runtime. Martha stores their full
  paths in the project. Review the build log for missing files or DLL name
  conflicts. Exercise the features that load those libraries on a machine
  without your development Perl or DLLs on its PATH.
- **Resources** adds project files or folders to the PAR payload under their
  project-relative paths. For example, read an added `assets/message.txt`
  with `PAR::read_file('assets/message.txt')`. The application’s existing
  `share/` folder is included automatically.
- **Generate** runs a fresh DLL scan and prepares a Makefile. **Save** writes
  it to disk. **Load** opens a saved Makefile. **Edit Makefile** opens the file
  in your preferred editor, and **Run Makefile** runs the saved recipes.
  **Build EXE** on Package Application can generate, prompt to save, and run
  in one workflow. A failed generation preserves the last saved file.
  Generated Windows recipes use the selected Perl and PAR::Packer directly
  so wxWidgets paths with spaces are quoted correctly.

Newly generated recipes build into a private, same-volume candidate folder.
Martha validates the candidate's PE subsystem and checks the current build
inputs before publishing the EXE. The existing EXE remains in place if
validation or publication fails. `gmake -f Martha.mk` and
`gmake -f Martha.mk all` both build; the standalone finalizer requires the
Martha installation that generated the recipe. `clean` deliberately does not
delete output files. Regenerate older Martha recipes rather than running
their unsafe default cleanup target. A custom or edited recipe can be run
manually after review, but its output is not certified for Rebuild All.

Saving WXP, generated Makefiles and installer scripts stages the bytes before
replacement. If the destination changes after review, save again only after
reviewing those changes. Replacement errors report recovery locations when
needed. Schema 9 saves the independent overwrite preferences per project and records per-mode artifact locations and generated-script
fingerprints; opening a project does not upgrade the saved file until you save.
Moved projects require regeneration/review and must reselect external output
destinations.

**Update Preview** displays the current installer settings without changing a
saved script. **Save .iss**, **Build Installer**, and **Rebuild All** generate
the script from current project settings. New scripts use the project's
installer directory; identical scripts are reused without a write. Changed
scripts offer Overwrite, Save As, or Cancel. Config > Preferences has an
independent, off-by-default **Always overwrite generated installer scripts**
setting for the current project, saved with the .wxp. It applies only to unchanged bytes previously generated by Martha;
external edits still require explicit consent. Cancel preserves the old file
and preview. To intentionally compile a custom script, load or edit its text
and explicitly choose Custom Script on the Installer tab (not the dashboard).

Generated installers compile in a private release folder using the reviewed
script bytes and the current verified application executable. Only a matching
fresh installer is promoted. Edited/custom scripts compile manually into a
private folder and their outputs remain unverified. Use the reported output
path for manual review; Test Installer requires a verified managed result.
Generated installers use cooperative CloseApplications behavior; legacy
scripts containing force-close commands are not modified merely by opening
them and require explicit review before manual compilation.

Save the Martha project to keep your module, DLL and resource selections.
Use **Copy All Output** to copy the diagnostic log.

Martha's own rose artwork is in `share/martha-rose.png` and
`share/martha-rose.ico`. Use the ICO when building an EXE or installer for
Martha itself. Windows owns the appearance of its native file and folder
pickers, including their title bars.

For a future Linux or BSD port, the editor entry point is in
`App::Martha::Platform`. The packaging workflow uses Strawberry shell setup,
Windows DLL and wxWidgets discovery, CMD recipes, and Inno Setup.
