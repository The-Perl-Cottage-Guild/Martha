# Martha release notes

## 0.005_54 (title-bar qualification candidate)

- Keep Windows-native title bar and window controls while retaining classic client controls.
- Verify normal, maximized, minimized and restored window states; qualify both inherited and explicit shortcut icons.
- Align build-profile acceptance with the dashboard's Current status.

## 0.005_53 (workflow candidate)

- ZIP candidates stay private until the verified executable and project inputs are rechecked.
- Successful Quick Package and project reopen return directly to the dashboard.
- Output folder selection distinguishes current and earlier builds, ZIPs and installers.
- Artifact results persist for clean saved projects; inactive desktop artwork is not an installer input.
- Correct the PAR launcher's named icon group before resource editing; remove the redundant configuration note to keep more log lines visible.

## 0.005_48 (import and activity test candidate)

- Browse to an external entry and choose Import Script, Import Folder or Cancel.
  Both import choices keep the active project identity and original files.
  Folder contents retain their relative layout; existing paths are never merged or replaced.
- The same import file picker accepts single Perl scripts and archives.
- Global green/amber/red LED cluster shows working/ready, waiting and failed
  states on every main tab, without additional labels.
- Missing Makefile, .iss and .wxp files use their established paths without
  save dialogs; existing changed files retain overwrite protections.
- Native Windows qualification is required before promotion.

## 0.005_47 (project workflow test candidate)

- New Project creates a named directory and a saved .wxp immediately, even without a Perl entry.
- Use Browse to choose or paste the path to a script within the active project. Import an external folder or archive as a separate project.
- Import activates the new project only after successful persistence. Copied source is retained for recovery if saving fails.
- The active project is named in the title bar, with an asterisk for unsaved edits.
- Packaging Workflow is framed with a native group box; unavailable tabs explain their prerequisite.
- Windows qualification is required before promotion.

## 0.005_46 (tab appearance test candidate)

- More prominent tab captions with restrained single-color pictograms.
- All notebook navigation remains native, including nested tabs.

## 0.005_45 (visual test candidate)

- A quiet antique-gold inner border across all tabs and Martha-owned dialogs.
- The native Windows control palette, system dialogs and packaging actions are unchanged.

## 0.005_44 (qualification candidate)

- Recognize same-file base classes without attempting to install fictitious modules.
- Preserve explicit imports and real selected-Perl module load errors.
- Give batch builds a structured completion result independent of UI wording.
- Expand upstream Wx::Demo qualification with explicit plugin source resources and actual module options. Native qualification is pending.

## 0.005_43

- Rebuild All forces fresh EXE and installer builds with current settings.
- Application version +1 supports numeric suffixes without requiring semantic versions.
- Generated Makefile and installer overwrite preferences are independently saved per project, off for new and older projects.
- Bundle the official checksum-pinned rcedit x64 binary with its MIT license.
- CLI --rebuild uses the same full-rebuild operation.

## 0.005_42

- Match generated Makefile overwrite policy for installer scripts, with a
  separate persistent preference and safe handling of external/custom edits.
- Apply current project settings during save and compile.
- Regenerate old Makefiles inside Build EXE or Package App rather than requiring a separate manual Generate step.
- Set up verified application-icon tooling on demand, no restart required.
- Include UNIVERSAL when dependency discovery establishes it is required.

## 0.005_41

- Missing EXEs invalidate build state without generating Perl hash warnings.
- Makefile review accurately explains source fingerprint or line-ending
  changes; overwrite remains an explicit choice unless previously authorized.

## 0.005_40

- Run ISCC with literal arguments rather than shell interpolation, including
  the normal Program Files (x86) path. Capture compiler output and errors.
- Restore Play's source fallback without weakening executable validation.
- Correct legacy acceptance fixtures to reflect the verified-build workflow.

## 0.005_39

- Recognize byte-identical DLL aliases and preserve native dependency provenance.
- Offer recheck and rebuild when a saved Makefile is stale or a scan failed.
- Normalize installer controls and reduce repeated activity messages.
- Add a Windows desktop-backed batch command and portable input planning.
- Add extended standalone wxPerl applications plus the upstream Wx::Demo,
  outside the distribution, and test the actual shared packaging handlers.
- Continue independent qualification checks after a failure to collect evidence.

## 0.005_38

- Enable project controls and tabs only when their prerequisites are available.
- Configure branding before building an EXE, and preview inherited icons.
- Repair legacy zero artwork paths while preserving independent shortcut tasks.
- Default Finish launch choices to checked and preserve deliberate preferences.
- Compact the Update Preview button; correct preview dimensions and scaling.
- Add control-state, persistence and native wxPerl regression tests.

## 0.005_37

- Recover valid projects containing legacy JSON boolean flags without manual editing.
- Validate each serialized project before writing it, protecting the existing file.

## 0.005_36

- Correct Windows path comparisons in two regression suites that blocked installation.
- Add visible Convert to ICO buttons for all four icon fields on Branding.

## 0.005_35 — development acceptance build

- Preserve last known good executables and installers; validate new candidates.
- Import local directories in place or copy them; preserve Perl profile choices.
- Follow reachable Perl modules and recursive native imports; review unresolved edges.
- Detect source, recipe, branding and startup behavior changes before packaging.
- Synchronize versioned diagnostic output; stop safely after the current stage.
- Convert images to multi-size Windows ICOs; Finish-page launch defaults to checked.
- Verify portable ZIP contents and reveal the latest output.

Windows interactive acceptance remains pending. See the repository acceptance checklist.

## 0.005_34

- See whether the selected startup configuration is ready to build, up to date,
  or needs rebuilding, with specific reasons and verbose diagnostics.
- Run a current EXE or choose Build and Run when it needs rebuilding.
- Choose **Package App** with an existing Perl source to build through the installer.
- Use **Run Perl Source** and **Create ZIP**. Review changed generated Makefiles
  or opt into always overwriting them in Preferences.

## 0.005_33

- Use consistent button widths and icons, including **Run EXE**, **Find DLLs**,
  and **Copy Output**.
- Choose where to save the portable ZIP. Repeated exports of the same app
  version suggest the next numbered filename.
- Run a console build in its own Windows console. Switch startup modes
  without losing a valid build.
- See which scratch or output folders are low on space.
- Open **Config > Dependency Provenance** for saved reasons, resolved paths,
  discovery methods, and confirmed native import links.

## 0.005_32

- Use the packaging dashboard to see which step is working, finished, or
  needs attention. After verifying the individual steps, save the project
  to enable **Build Through Installer** for later source edits.
- Review differences before overwriting a saved Makefile. Use **Save As**
  to keep both versions.
- Offer an unchecked **Launch** choice on the generated installer Finish page.

- Watch the bottom-right progress bar while Martha finds DLLs or builds the EXE.
- Use **Verbose output** on either **Makefile** or **Package Application**.
  Both checkboxes reflect the same saved setting.
- Find the active Perl environment's name in the bottom status bar.
- Use **Generate** first in the Makefile action group. It checks dependencies,
  discovers DLLs, and prepares the Makefile for review.
- Use **Test EXE** to launch the packaged application and see its output and
  exit status. Verbose output includes commands, dialog responses, and the
  relevant Martha handlers and source lines.

## 0.005_31

- Find and package wxWidgets DLLs when wxPerl reports their Windows short paths.
- Use **Copy Output** above the Package Application log to include the release
  and build errors in a report.

## 0.005_30

- Use the new Import toolbar button next to Open. Save uses a floppy-disk icon.
- Import shows the current phase and elapsed time. It saves the project under
  its folder name by default and offers a separate project filename field.
- Find up to six recent projects in the File menu. New projects and imports
  start from **Documents/wxPerl** by default.
- Save or defer an unsaved project on exit. Martha-created import folders can
  be deleted after a separate confirmation.
- Turn on **Verbose output** from Package Application to get more detail
  across Martha's output. The setting starts off and is remembered.
- Choose **Hide console** or **Show console** under **Start up Behavior**.
  New projects start with **Hide console**.
- Open the Martha wiki from **Help → Online Documentation**.

## 0.005_29

- Show the exact Martha version in output, including copied logs. Run
  `martha --version` from the shell to check the installed release.
- Enable **Verbose Martha diagnostics** under **Config → Preferences** for
  more detail when tracking down build and runtime problems.

## 0.005_28

- Import a local directory with **Browse Folder…**. Martha copies it into a
  new project folder and looks for the Perl entry point there.
- Dependencies that satisfy the project requirements appear as **Found**.
  **Reinstall checked dependencies** makes those rows selectable. Turning
  it off clears those selections.

## 0.005_27

- Fix **Save and Use** so named Perl profiles and their selected DLLs
  are saved. If saving fails, the dialog keeps the edits for retry.

## 0.005_26

- Register and verify multiple Strawberry Perl installations and pick one
  from the packaging screen.
- Switch between Release and Console diagnostics configurations. Each can
  use a different Perl and separate outputs.
- Reuse DLL choices from a named Perl installation. Project DLLs remain
  editable under Shared Libraries.
- Open moved projects with relative paths where available. Review saved
  Makefiles and Inno scripts after moving the project.
- Use the smaller CPAN test archive. Install Inno Setup separately to
  compile Windows installers.

See the [installation instructions](Home.md) and [release history](../../Changes).
