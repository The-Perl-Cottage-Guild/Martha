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
