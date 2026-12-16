# Martha 0.005_41 — conference development release / agent handoff

## Release identity and installation

- Repository: The-Perl-Cottage-Guild/Martha; maintained default branch master.
- Application source: 76221bd9c113efc2ceaf6001951c0e1acbc617a0
- Qualification-only follow-up: 607955decf79ae5ad5cb2cf0005fb4f3cf86117d
- Published tarball branch: test-download-0.005_41 (d6918dc).
- GitHub development release: v0.005_41. Do not mutate published files or
  upload to CPAN without explicit maintainer approval.

Use the selected activated Strawberry Perl (5.42.3.1 community wxPerl 3.011
regular or PDL archive qualified):

    perl -S cpanm --verbose https://raw.githubusercontent.com/The-Perl-Cottage-Guild/Martha/test-download-0.005_41/releases/App-Martha-0.005_41.tar.gz
    martha

Artifacts and SHA-256:
- Source archive: https://raw.githubusercontent.com/The-Perl-Cottage-Guild/Martha/test-download-0.005_41/releases/App-Martha-0.005_41.tar.gz
  c24953c08887c0e72889ed28c2f8783c2502245629075db033b83baa4df15ed7
- Martha installer: https://github.com/The-Perl-Cottage-Guild/Martha/releases/download/v0.005_41/Martha-Setup-0.005_41-x64.exe
  07d56bff5f9346772c08523a1f422ad5e8691795edcf34e358260aea100fd401
- Example application archive (unchanged source examples from 0.005_40):
  https://raw.githubusercontent.com/The-Perl-Cottage-Guild/Martha/test-download-0.005_41/releases/Martha-wxPerl-Examples-0.005_41.zip
  82ef361b193d9c01b067e2b69492f33142ed8655faef79d6864d802a5621ce4a

The installer is an installer for Martha into an existing portable
Strawberry/wxPerl environment, not a bundled Perl distribution. Its Finish
page offers Run Martha checked; uninstall removes the launcher and shortcut,
retaining the Perl installation. The example ZIP is separate from CPAN's
source archive, and includes the unmodified upstream Wx::Demo source.

## Verification and conference disposition

- Source and built distribution: 27 test files, 401 assertions.
- Native branding/ICO controls: 53 assertions on actual Wx.
- Eight original wxPerl apps: 140 model assertions and all eight source
  desktop smokes.
- Native release-gate run 49742104722: regular and PDL fresh cpanm install,
  full Hello Desktop and Field Notes source/EXE/ZIP/installer/installed
  launch/uninstall and repeat ZIP, real NHC Explorer via 8.3 alias,
  byte-verified EXE and Play, dependency/DLL provenance, clean PATH,
  imported folder working-copy choice, profile persistence and cross-mode
  artifact retention, Makefile change permission/cancel, missing EXE without
  the previous odd-hash warnings, recursive resource/DLL relocation,
  exported example 1.0.0/1.1.0 upgrade and uninstall preserving preferences,
  cancellation and versioned logs.
- The ACTUAL published setup was installed into a fresh regular tree; its
  Start Menu shortcut opened the Martha window, normal close worked,
  standalone uninstall removed shortcut and launcher and retained Perl.
- Upstream Wx::Demo 0.22 source: 100 Windows inventory entries. Packaging
  refused before building because two inline Base classes are treated as
  missing external modules. The complete native pack/ZIP/install/uninstall
  path is NOT qualified; see the compatibility logs artifact.
- Source job was green in run 49742104722; every release-gate check passed,
  but that job ended red because PowerShell propagated the nonzero status
  of the separate exploratory demo test. The QA-only follow-up explicitly
  returns the correct gate status and separately records the unsuccessful
  probe. Requalification run 49745597119 passed both source and Windows jobs. All seven individually logged native checks exited 0; both CLI applications, NHC, native branding, standalone setup and upgrade checks passed again. The separate upstream Wx::Demo compatibility probe again reported 100 source demos and exit 1 at dependency review. The release gate is green; full Wx::Demo packaging remains explicitly unqualified.
- Prior 0.005_40 complete release-gate baseline: run 49738313193.

Detailed checkpoints: qa/acceptance-039.md, qa/acceptance-040.md,
qa/acceptance-041.md. Native run:
https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49742104722
and follow-up:
https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49745597119.
Original failing demo evidence:
https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49742104722/artifacts/16972994466

Recommendation: freeze 0.005_41 for the conference. No substantial extra
features before the event. Do not claim that all possible Perl applications,
all eight packaged apps, every environment or full Wx::Demo are qualified.

## Resume without conversation history

1. Pull master, read DESIGN_PHILOSOPHY.md, Changes, README.md, docs/wiki/Home.md,
   qa/acceptance-041.md, this document and the pinned native run.
2. On the previously used authorized server the detached worktree is
   /tmp/martha-conf39-1797399074 and persistent checkpoints are
   /root/martha-checkpoints/release-0.005_41. Verify HEAD and remote status;
   do not use its untracked old archives as source. The GitHub source and
   download branch are authoritative; no server is required to resume.
3. Run prove -l t/*.t and perl xt/run-applications.pl. For actual Wx controls
   on a Linux desktop/Xvfb run xvfb-run -a perl -Ilib qa/branding-check.pl bin/martha.
   Windows qualification must use the native workflow and actual installed
   cpanm distribution rather than mocked packer/installer.
4. Use .github/workflows/development-windows-041.yml as the native release
   qualification reference. It downloads the public immutable tar, compares
   source and package content, validates metadata and MANIFEST, compiles the
   installer with ISCC, preserves already published assets on QA-only reruns,
   and runs qa/cpan-release-smoke.ps1. Future application changes need a new
   version, clean Dzil build, distinct test-download branch and installer.
5. Batch related defects and test updates; retain the source, installer and
   example archives with checksums and release notes. Do not overwrite
   external edits, suppress real probe failures, or confuse fixture changes
   with application changes.

## Post-conference priorities

1. Generalize dependency discovery for real multi-package source files and
   use-base inheritance without falsely certifying a missing require or
   arbitrary package declaration. Use Perl-aware static evidence; retain
   origin and runtime verification. The unmodified upstream Wx::Demo is
   the acceptance case. Its CoreHints.pm contains Wx::DemoHints::Base and
   Wx::DemoHints::CoreHintBase; there are no standalone .pm files for them.
   Do NOT install fictitious dependencies or alter the upstream source to
   manufacture a pass. Next check dynamic Module::Pluggable discovery,
   plugin inventory parity, the original demo-module source display and
   embedded files/XRC on a clean machine, and native installer upgrade.
2. Expand full native package coverage from Hello Desktop and Field Notes
   to the remaining six original examples, testing actual GUI workflows
   and increasingly demanding valid application forms; explicit wxGlade,
   DialogBlocks and manual Perl examples, runtime-loaded plugins and
   dependencies with resource paths. Keep invalid-case recovery tests too.
3. Finish explicit optional code-signing configuration. The existing helper
   does not constitute an end-to-end signed release workflow. Do not store
   or expose signing secrets; verify signed application and installer
   artifacts. Existing EXE icon injection needs optional MARTHA_RCEDIT;
   test true PE resource changes and preserve the packed payload.
4. Keep CLI commands desktop-backed on native Windows until the shared
   packaging engine is separated safely. Linux plan is portable, not a
   promise of native Linux packaging or fully headless Windows builds.
5. Resolve remaining user acceptance of visual layout on actual Windows
   settings, DPI/keyboard/accessibility checks, and custom build file review.
   Preserve documented project format portability, safe overwrite decisions,
   diagnostics, installer defaults and the respect-for-worker principles.
6. The dist is development/testing quality (no CPAN publication). Seek
   explicit maintainer approval for any CPAN upload after interactive
   acceptance and final packaging/signing decisions.

This handoff documents the verified conference scope, not a claim of
perfection or a commitment to deliver every deferred enhancement.
