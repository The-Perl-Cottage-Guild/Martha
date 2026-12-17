# Candidate 0.005_50
Human failure reports (Field Notes and Artwork Proof) passed dependency probes and DLL discovery (23 DLLs each), then failed to advance after Makefile generation. The source reproduction showed that opening a fresh WXP with blank EXE and installer names left the operation key inconsistent with the scan's subsequently initialized EXE filename.
- Regression exercises actual operation initialization, queue completion and first Makefile write. Legitimate changes still halt.
- Quick Package defaults to containing folder copy; preserves entry and adjacent resources. No silent exclusions for directories that might contain legitimate resources. Existing recursive-destination and link protections remain.
- Neutral original pearl icon and 24-bit BMPs are bundled. Blank fields use defaults or inherit application icon. Custom fields remain supported; running frame icon is source-owned.
- Failure and cancellation messaging, activity indicators, copy diagnostics, view output and retry.
- Windows native check exercises both examples using actual Quick Package (only input dialogs simulated), verifies EXE, installer, portable ZIP and independent smoke. Existing CLI lifecycle and rebuild checks still run.
