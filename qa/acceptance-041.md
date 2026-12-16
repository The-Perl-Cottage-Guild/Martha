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

No CPAN upload. Windows exploratory results and final handoff will be appended
after CI. Keep 0.005_40 independently downloadable as a verified fallback.
