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
