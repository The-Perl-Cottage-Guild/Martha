# Post-0.005_41 acceptance batch (2026-12-16)

Development candidate 0.005_42, branch qa/post-041-batch; base ff0d6b2.
Do not alter the published 0.005_41 artifacts.

## Wx::Demo installed entry: EXE fails after successful build

Windows interactive acceptance: Run Perl Source exited 0, Makefile/build
exited 0, Inno compilation exited 0, but Run EXE exited 2. The versioned
log shows that Martha's probe discovered both UNIVERSAL.pm and
UNIVERSAL/require.pm, but the packaged program reported:
"Can't locate UNIVERSAL.pm in @INC" at UNIVERSAL/require.pm line 7.
The source used the entry point under the selected Perl's site/bin directory;
this is distinct from the imported upstream distribution, whose inline-class
dependency check is tracked in qa/acceptance-041.md.

Independent Linux reproduction using actual PAR::Packer, with
UNIVERSAL::require installed:

    printf '%s\n' 'use UNIVERSAL::require; print "loaded\\n";' > demo.pl
    perl demo.pl
    pp -o demo demo.pl
    ./demo
    pp -M UNIVERSAL -o demo-forced demo.pl
    ./demo-forced

Unforced EXE fails with the same missing UNIVERSAL.pm; forced EXE exits
successfully; archive inventory confirms UNIVERSAL.pm is present only in
the forced variant. This isolates a real packer omission. Candidate:
automatically add -M UNIVERSAL when the project dependency probe reports
UNIVERSAL or UNIVERSAL::require, directly or as an observed load. Log
the reason and deduplicate user overrides. Pure regression tests cover
both cases and unrelated modules. Native requalification still required.

Do not mistake the successful compile or installer execution for proof
of application runtime. Full Wx::Demo qualification requires inventory,
resources, portable launch, installed launch and uninstall. Keep the
upstream code unchanged. Separately review GUI importing/packaging an
installed script: the log's artifacts were emitted inside Perl's site/bin
tree despite the project file being elsewhere. Avoid accidental changes
to the interpreter installation; test project-relative output and source
copy/import behavior.

While remaining user import tests are in progress, collect related fixes
in this batch. Keep 0.005_41 immutable.

Candidate validation: GUI entry syntax OK under Xvfb; all 27 test files,
407 assertions passed under Xvfb. Windows CI not yet run for this batch.


## Installer script overwrite UX (0.005_42)

Observed Windows screenshot: Review Installer Changes blocked with
"Both the preview and the saved script have edits" while the current
checked launch preference contradicted the old preview's unchecked flag.
The previous workflow compared editable preview and disk fingerprints
before regenerating; even legacy missing ownership evidence could enter
the conflict branch. A successful managed compile silently overwrote some
owned scripts rather than asking, unlike the Makefile path.

Generated candidates now come from current settings, not the stale
preview. Save/Build/Package use a common ownership-aware review: first
save uses the project installer directory, identical bytes are reused,
changed bytes require consent unless the exact previously generated
bytes are owned and the independent preference is enabled. External
edits never silently overwrite. Update Preview does not write the disk.
Cancel does not change the prior preview or file. Save As preserves the
prior file. Intentional custom preview compilation on the Installer tab
is still available through an explicit choice; it is not certified by
Package App. GUI text line endings are normalized at the widget boundary;
disk fingerprints retain exact bytes.

qa/installer-overwrite-check.pl tests actual GUI handlers: 33 assertions
passed under Xvfb, including first save, unchanged reuse, cancellation,
remembered preference, external changes, conflict resolution, Save As,
and real checked/unchecked launch flags in saved bytes. All 27 unit test
files (406 assertions) passed after replacing the obsolete conflict
classifier tests with shared overwrite policy tests. The Windows release
gate also runs this new GUI acceptance test and an actual standalone
UNIVERSAL::require CLI/EXE regression; full Wx::Demo is still a separate
compatibility probe. No new CPAN dependencies: UNIVERSAL::require is
installed only for the native QA fixture.

## Reopened NHC Explorer, current branding, Package App

User supplied project had format 8, existing saved Makefile and installer
script and no generated ownership fingerprints. Both were incorrectly
treated as blockers requiring separate manual generation. Package App
and dashboard Build EXE now send an unverified existing recipe into the
normal generation/overwrite workflow instead of refusing or running it
implicitly. Run Makefile remains deliberate for custom recipes. GUI
regression now covers both entry routes (40 assertions total).
Installer-only branding changes reuse a verified current EXE; application
icon changes regenerate it.

The user also encountered an environment-variable/restart instruction when
an application icon was selected. The build now offers a first-use download
of the official rcedit 2.0.0 x64 asset, verifies the pinned SHA-256
3e7801db1a5edbec91b49a24a094aad776cb4515488ea5a4ca2289c400eade2a,
caches it beneath LocalAppData, and resumes without restarting. An
explicit override is available in Preferences; batch builds with an
application icon use the same verified downloader. The new recipe embeds
the selected executable's absolute path, and the tool becomes a
fingerprinted native build input. Verified the actual download using
Martha's Perl code on Linux. Native CLI gate exercises automatic tool
setup and an application icon with the UNIVERSAL runtime fixture.
All 28 test files (412 assertions), actual GUI overwrite and build-entry
checks (40 assertions), and verified HTTPS download pass locally. Full
Windows qualification of 0.005_42 is still pending.
