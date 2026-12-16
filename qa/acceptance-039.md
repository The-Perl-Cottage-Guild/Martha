# Martha 0.005_39 acceptance checkpoint

Base: master dc62fd34b68441de1acb9423c9185e39bbd28fb2 (0.005_38).
Conference priority is the Windows packaging path; avoid broad redesign.

## Tests and evidence

- Portable Perl regressions: 26 files, 395 assertions.
- Actual Wx frame (Linux Xvfb): 53 assertions, including rendered installer
  button widths, defaults, batch icon and JPEG-to-PNG conversion, project
  save/reopen and state gates.
- Eight substantial hand-written wxPerl apps: 140 model assertions and all
  eight actual desktop smoke checks passed on Linux. See xt/applications.
- Upstream Wx-Demo-0.22 is unmodified, with its local modules and resources.
  Its --list ran with the Linux wxPerl installation after adding prerequisites.
  Full native Windows packing of all dynamic demo modules and resources is
  outstanding; compare against the source runtime's actual list.
- Both pinned regular and PDL Strawberry 5.42.3.1 community wxPerl 3.011
  ZIPs were downloaded and verified against the hashes in cpan-release-smoke.ps1.
  In the selected runtime directories (c/bin, perl/bin and private Wx DLL
  folder), copies of libgcc_s_seh-1.dll, libstdc++-6.dll and libwinpthread-1.dll
  had identical SHA-256 values per basename:
  - libgcc_s_seh-1.dll: 89f1eaf8576f691e1aafc8707173618a74b8c82d6d0ac17a1be62c76a6c79aa1
  - libstdc++-6.dll: 7b787b2436175470328e47193c292b047a4cac9df7ad4b5800b2f876fe305832
  - libwinpthread-1.dll: 4bde68fbb2c6a9a64535928fc505056ebf6f5dc44f82ea2eaac3c714dc22ce79
  Other toolchain private copies must not be added indiscriminately.
  Native graph tests require different hashes to remain blocked.
- The Windows workflow installs the candidate with cpanm in regular and PDL
  Strawberry. Runs actual source GUI checks, CLI/GUI shared-handler packaging,
  and the pinned NHC 8.3-path/native graph test. Failures after installation
  are collected so independent checks continue. Native certification awaits CI.

## Scope and open acceptance

The CLI is an experimental desktop-backed adapter, not a second packer. It
never installs missing dependencies automatically and refuses unreviewed
custom build files. Generated project and artifact state persist using the
same GUI serializer. Default target is EXE plus installer, with optional ZIP.
Test the GUI reopen of batch projects and repeated builds after external
source edits on Windows, including startup mode changes. Test signing and
actual rcedit icon injection separately; explicit EXE icon still needs the
external editor. Full headless and Linux packaging, broader dynamic-load and
resource coverage, complete Wx::Demo and all eight native builds, and
signing UI remain follow-up work. Do not call these qualified until run.

No CPAN upload authorized.
