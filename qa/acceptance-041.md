# Conference stabilization — 0.005_41

Baseline: 0.005_40 source commit 3712896ca1bc0aeac42bce9c2b648d224157815e,
QA commit 0f5d60eca451a52a46ae1142520f3fb433399290, fully green native run
https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49738313193.
That run installed with cpanm in regular and PDL Strawberry, tested native
branding, eight application models and source desktops, Hello Desktop's full
CLI packaging, known NHC 8.3 alias and relocation, project import and
persistence, two console modes, overwrite safety, cancellation and installed
upgrade/uninstall. It still produced two hash-construction warnings when a
known EXE was missing, and Makefile comparison could incorrectly describe
a source-fingerprint-only change as two end-of-file markers.

0.005_41 narrowly corrects those two application defects, tests the actual
missing file through the GUI validity path, explains line ending changes,
preserves overwrite ownership/consent and adds no new controls. Unit tests
cover both logical and byte-only Makefile differences. No wxGlade layout
change is required.

Additional qualification: actual Field Notes CLI packaging and repeat ZIP
with the same existing native handlers, fresh standalone installer into an
independent Strawberry tree (per-user shortcut, actual launch and uninstall
while retaining the selected Perl environment), upstream unmodified Wx::Demo
with its declared prerequisites. The latter is a distinct compatibility
probe: compare its source and packaged module inventory, verify portable
ZIP, installed launch and uninstall if the preceding checks pass. Do not
misrepresent a partial or failed probe as certified. Source list confirmed
on the Linux Wx host after installing declared prerequisites (104 lines of
output; exact Windows inventory established by native test). The full
Wx::Demo runtime discovers plugins and reads its own files, which is more
demanding than ordinary static wxPerl applications.

## Artifacts (immutable once published)

- https://raw.githubusercontent.com/The-Perl-Cottage-Guild/Martha/test-download-0.005_41/releases/App-Martha-0.005_41.tar.gz
- https://github.com/The-Perl-Cottage-Guild/Martha/releases/download/v0.005_41/Martha-Setup-0.005_41-x64.exe
- https://raw.githubusercontent.com/The-Perl-Cottage-Guild/Martha/test-download-0.005_41/releases/Martha-wxPerl-Examples-0.005_41.zip

No CPAN upload. Keep 0.005_40 independently downloadable as a verified fallback.

## First Windows qualification of the published 0.005_41

Source commit 76221bd9c113efc2ceaf6001951c0e1acbc617a0.
Download commit d6918dc (immutable test-download-0.005_41 branch).
Archive SHA-256 c24953c08887c0e72889ed28c2f8783c2502245629075db033b83baa4df15ed7.
Examples SHA-256 82ef361b193d9c01b067e2b69492f33142ed8655faef79d6864d802a5621ce4a.
Installer SHA-256 07d56bff5f9346772c08523a1f422ad5e8691795edcf34e358260aea100fd401.
All three fetched from their public HTTPS URLs and matched the local archive
or published installer bytes.

Run https://github.com/The-Perl-Cottage-Guild/Martha/actions/runs/49742104722
confirmed the source job (27 files, 401 assertions and developer manifest),
fresh regular and PDL cpanm installations, 53 actual branding assertions,
eight application model and desktop tests, Hello Desktop AND Field Notes
full CLI build, ZIP, installed execution, uninstall, repeated build and ZIP;
NHC's 8.3 alias, verified EXE and Play, dependency provenance, clean installed
execution and uninstall; source import, selected profile persistence, both
startup modes, missing-EXE validation with no Perl warnings, generated
Makefile consent and cancel, resource/DLL relocation, two-version per-user
upgrade retaining preferences, uninstall and cancellation.

The published standalone setup itself was installed into a fresh independent
Strawberry environment, the Start Menu shortcut opened the Martha window,
normal close succeeded, uninstaller removed shortcut and launcher, and
selected Perl/Martha module remained valid. All release-gate checks passed.

The full unmodified Wx::Demo 0.22 produced **100 Windows source inventory
entries** after its declared dependencies were installed. Packaging correctly
stopped before scan/build rather than claiming a complete executable. Its
CoreHints.pm defines several classes in one file, including
Wx::DemoHints::Base and Wx::DemoHints::CoreHintBase. The static prerequisite
scanner currently treats those in-file base classes as external modules,
although the upstream source runs. Module discovery and self-source/resource
lookup in a packed demo remain additional open compatibility challenges.
Do not attempt to install fictitious CPAN modules, alter the upstream fixture
to pretend success, or certify its ZIP/installer. The complete evidence is
available in the workflow's wx-demo-compatibility artifact (16972994466)
and the server checkpoint. These are legitimate cases for the next
dependency-graph phase rather than pre-conference scope creep.

Although the release-gate checks all passed, the wrapper continued to return
the distinct compatibility probe's nonzero exit via PowerShell's LASTEXITCODE.
Correct this reporting mistake without changing the native checks, retaining
the explicit unsuccessful compatibility status in the run summary and
artifact. Requalify the same immutable 0.005_41 distribution, no source
version bump for reporting-only correction.

