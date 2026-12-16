# Martha 0.005_43 — development acceptance checkpoint

Follow-up to 0.005_42 Windows user acceptance: NHC Explorer installed and launched,
but user saw an older EXE and a generic wxPerl window icon. The _42 Windows
qualification failed while downloading the icon tool on the runner (Windows
path/junction recursion) and a stale Preferences test expected three rather
than four fields. This candidate bundles the exact verified upstream rcedit
2.0.0 Windows x64 binary and MIT license. No first-use download required.

## Changes and verification

- Rebuild All always scans and regenerates recipes and compiles both the EXE
  and installer, with safe staged replacement even for identical bytes.
  Identical recipe bytes need no overwrite prompt. Does not launch or ZIP.
- Project schema 9 stores separate overwrite preferences (default off); old
  global preferences are deliberately not imported. Explicit consent and a
  fresh .wxp save are required for persistence. Hand edits still require review.
- Application version +1 increments the trailing decimal run, preserving
  leading zeros and nonsemantic prefixes; custom installer names remain intact.
- `martha build PROJECT.wxp --rebuild` uses the same operation. Normal CLI
  runs remain incremental. The native acceptance test now repeats a current
  build and checks both file modification times and a new operation ID.
- Native CLI icon acceptance extracts the actual PE icon with Windows APIs,
  and independently runs the EXE. The running frame icon is controlled by
  application source (Wx::Frame SetIcon/SetIcons), not the PE resource.

Local Linux regression: 28 scripts, 430 assertions PASS, both checkout and
built distribution. GUI installer overwrite check: 45 assertions PASS,
including persisted/reopened and reset project preferences. The publisher
GUI fixture confirmed version synchronization and four Preferences fields;
full fixture is Windows-specific and failed on Linux layout/native Perl checks.
Windows CI and interactive NHC acceptance remain outstanding; the distribution
is a development build, not a CPAN upload. Prior upstream Wx::Demo runtime
and broad native acceptance limitations remain tracked in earlier checkpoints.

## Resume

Use the immutable test-download-0.005_43 branch for the tarball and SHA256SUMS.
Follow the Windows development-043 workflow for native cpanm and installer
qualification. Compare release and console modes, PE icon in Explorer,
installer wizard branding, and timestamp replacement on two Rebuild All clicks.

## First native result and qualification-only follow-up

Run 49871981389 completed with two release-gate test failures.
The log shows Hello Desktop and Field Notes passing clean-PATH CLI, ZIP,
install, uninstall, reuse, and Hello Desktop's forced rebuild. NHC fixture
accepted the real 8.3 alias, opened through Test EXE and Play, and installed,
launched and uninstalled from clean PATH. Publisher/layout 246/246 and
installer-overwrite 45/45 passed, as did import/relocation, dependency-stop,
two-version app upgrade and the standalone Martha setup lifecycle.

The generated UNIVERSAL recipe explicitly contains `"-M" "UNIVERSAL"`
and the selected bundled rcedit invocation, but the test rejected the quoted
option before its PE extraction and runtime checks. The profile fixture
still asserted schema 8 after the intended upgrade to 9. Correct both
assertions without changing the published archive or bypassing subsequent
runtime/portability checks.

The NHC fixture now also exercises four real GUI Rebuild All clicks on a
saved/reopened project: two unchanged, one external source marker edit and
one branding-only edit. Check timestamps, operation IDs, installer identity,
custom output name, PE color before/after the branding change, installed EXE
and installed Start Menu artwork, and runtime marker from the altered source.
This is a public NHC source fixture, not the user's exact saved WXP.

The separate full upstream Wx::Demo probe returned 1 after listing 100
source demo entries. Local inline classes are unresolved before scanning.
The packaged original launcher, plugin/resource inventory, ZIP and installed
demo remain unqualified. Keep that probe and its exit visible. No CPAN upload.
