# Phase 2 Windows acceptance (Martha 0.005_35 development)
Status: **not run**. Use a disposable copy of NHC Explorer on Strawberry Perl
5.42.3.1 + PDL + wxPerl, native ISCC, and a second portable Perl profile.
Capture versioned Copy Output, actual artifact hashes, screenshots and exit codes.

- Import a local source tree; save as WXP. Use Hide console / Show console in
  turn; build only Hide, switch to Show, verify Build EXE is required. Build
  Show, run with visible console. Return to Hide, run without console. Close,
  reopen, verify each matching artifact and history only.
- Run a verified EXE that exits nonzero; confirm Build remains Complete but Run
  reports failure and exact exit after reopen. Replace an EXE with a different
  PE of same size/time or wrong subsystem; no direct current launch. Restore
  former exact bytes; source edit offers explicit Build and Run or verified
  previous with path/time. Previous run must not mark current test complete.
- Add a forced module after Generate but before first build; a pending old
  recipe is not runnable as current. Modify a generated recipe without
  changing its header; even with always-overwrite enabled, preserve it unless
  explicitly authorized. Cancel Save As, then start an unrelated action.
- Edit DemoFrame.pm adjacent to entry (also test recursive module) externally,
  retaining time and size if possible. Confirm build is stale and fresh
  caption appears after packaging. Edit unconsumed README; no staleness.
  Replace one resolved DLL with a different valid build of the same name;
  confirm native input verification prevents treating old EXE as current.
- Generate ISS first, then assign welcome/header artwork without Update
  Preview. Use Build Installer on dashboard and Compile on Inno Setup; both
  must compile actual selected assets. Verify wizard welcome, header and
  completion visuals in a real installation (not merely text preview).
  Replace image bytes at same path, change setup/shortcut icons; installer
  rebuilds without EXE repack unless application EXE icon changes. Remove art:
  report missing field/path and retain previous verified outputs.
- Edit ISS externally and in preview independently; neither manual edit is
  silently overwritten. Save preview to new name during conflict. Explicitly
  regenerate; preserve AppId unless the programmer chooses new identity.
- Use Package App once after prior setup. Installer-only edit must reuse EXE;
  matching verified installer should be reused. Missing compiler is reported
  before slow scan with EXE-only option. Cancel save, change source or mode
  during a scan if permitted, and simulate failure; no stale continuation
  fires. Package App never launches the product automatically.
- Fresh generated installer and Martha's own installer: Finish page offers
  Run after install selected by default, can be unchecked, and does not launch
  during silent install. Test existing projects with intentionally disabled
  launch option; choice remains unchanged.
- Native QA must include Windows quoting, sharing violations, Unicode paths,
  DLL/load diagnostics, low disk and cancellation, actual Wx control events
  and WXP round trips. Record any failure as open; no release based solely on
  portable tests.

## Additional finishing-point gates

- In-place import must retain the chosen source root and profile, never show
  Delete Folder on exit, and refuse replacement of an existing WXP. Copy mode
  leaves all original files unchanged. Test parentheses and spaces in profiles.
- For native recursion, test missing and ambiguous transitive DLLs, importing
  parent, selected Perl architecture, duplicate basenames, runtime-only plugins,
  and a missing objdump. Retain previous artifact evidence separately.
- Convert a transparent PNG, non-square JPEG and BMP into project-local ICO;
  confirm all five sizes, alpha and visible crop/fit choice in Explorer and
  extracted EXE/installer resources. Do not overwrite source art.
- Export ZIP to an arbitrary folder; unzip and compare the EXE SHA-256. Simulate
  write failure and destination collision; retain existing archive and EXE.
- Verify Stop after this step acknowledges the request and prevents later
  stages, including after handling late messages. It does not promise to
  interrupt an already-running external tool.
- Test keyboard focus and all buttons at 100%, 150%, 200% DPI, high contrast,
  and Narrator. Measure cold and warm dashboard refresh on NHC Explorer; test
  exact verification after same-size same-time file replacements.
- Record the NHC Explorer source and packaged version, console-mode PE
  subsystem, application output, installer images and actual installed launch,
  not merely existence of an executable. Repeat after external source edits
  from a real generator output and record the visible change.
