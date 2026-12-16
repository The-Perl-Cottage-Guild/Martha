# 0.005_40 batch fix checkpoint
Source parent: 140b90012b4791111bcba4787f03d03285073320.
0.005_39 Windows workflow 49728248411 passed source, both regular and PDL
cpanm installs, native branding controls and eight source apps. It passed
NHC's actual EXE discovery, creation and in-Martha launch, and native
dependency provenance. Three real installer attempts (CLI Hello Desktop,
NHC, export sample) failed at the same guard rejecting parentheses in
C:\Program Files (x86)\Inno Setup 6\ISCC.exe. Fix compiler invocation with
literal argument list and merged stdout/stderr; exercise in portable test.
Publisher test triggered an unintended real Build-and-Run because it assumed
Play would execute an unverified copied EXE. Subsequent failures cascaded
from that worker. Restore source fallback without bypassing verified artifact
policy. Test explicit source fallback/refusal and actual ZIP exports through
the CLI rather than fabricated build records. Keep independent test checks
and existing native acceptance coverage. Do not upload to CPAN.


## First native qualification of 0.005_40

Run https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49730306876
confirmed fresh cpanm installs and compilation in both pinned portable
Strawberry environments. All 53 native branding assertions and all eight
source application desktop tests passed. CLI built and reopened a real
Hello Desktop project, verified ZIP payload, ran with Strawberry off PATH,
installed, launched and uninstalled. NHC passed the 8.3 alias, verified EXE
launch from both Run EXE and Play, persisted provenance, and clean installer
install/launch/uninstall. Three QA checks need follow-up: the publisher asserted outdated wording
("Select a Perl source" vs "Open, import or select a Perl source to start.");
the retained console build actually validated, but its test expected the old
"Up to date" label instead of "Complete"; and the exported application
passed its first ZIP and installed-run verification before its repeat-build
fixture stopped at the intentional Makefile-overwrite review. Correct the
fixtures to use the current labels, current pending recipe fingerprint and
explicit per-change consent for owned generated Makefiles. Let the actual
compiler handler save/update the installer rather than prewriting the script.
Rerun without replacing the published distribution. The diagnostic that
reports both recipe lines as end of file for a source-digest-only change
should be improved in a subsequent application release.

## Second native qualification

Run https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49733215162
passed publisher, profile persistence, actual console/GUI builds,
mode restoration, overwrite confirmation/cancel and relocated project.
The export fixture successfully reopened a verified project and exercised
Package App through the real installer after an external source edit.
Its next version reopened the WXP from *before* that repeat build, so the
changed disk Makefile correctly no longer qualified as owned. Save the
repeat-build project before reopening, without changing overwrite policy.
Continue the version-upgrade/uninstall acceptance check. This is a QA-only
fixture correction, not a replacement of the immutable development release.

## Third native qualification

Run https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49735896240
passed both application versions (1.0.0 and 1.1.0), ZIP and installed
launch, preserved user preferences on upgrade, single uninstaller and
clean uninstall. All publisher and stop assertions passed. The outstanding
red run was caused by the folder-import fixture not handling the explicit
working-copy decision. Exercise the Copy Into New Folder choice and log
each native check's exit status independently. In a subsequent release,
force scalar context for the PE subsystem probe in _build_validity to
avoid hash-construction warnings when the previously built EXE is missing;
the actual missing-EXE validity assertions currently pass.

## Final native qualification

Run https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49738313193
completed successfully: source and Windows jobs green. All per-check native
exit statuses were zero. The two missing-EXE hash warnings were reproduced
without a test failure. Addressed in 0.005_41, together with the misleading
source-digest-only Makefile review diagnostic.
