# Post-0.005_41 acceptance batch (2026-12-16)

Unreleased work on branch qa/post-041-batch; base ff0d6b2.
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
in this batch. No new released version or published artifact yet.

Candidate validation: GUI entry syntax OK under Xvfb; all 27 test files,
407 assertions passed under Xvfb. Windows CI not yet run for this batch.
