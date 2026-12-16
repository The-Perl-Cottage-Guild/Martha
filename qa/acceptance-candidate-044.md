# Martha 0.005_44 qualification candidate

Separate trial based on 0.005_43 source and the qualification-only fixture
corrections. No published release asset changed.

Two application improvements are being tested. Same-file literal use base
inheritance can resolve to an earlier package with named subroutines after
the selected Perl confirms its corresponding module file is missing.
Explicit use/require, parent, declared/forced dependencies, nonzero
version constraints, other-file references and real load errors stay mandatory.

Batch builds now require the structured outcome of the requested operation,
in addition to artifact validity. A cancelled or failed rebuild must return
nonzero even if the previous artifact survives and remains current.

Independent Linux PAR testing of unmodified upstream Wx::Demo 0.22 matched
all 101 normalized source inventory entries using the explicit local
lib/Wx resource tree, actual available plugin prerequisite module files,
UNIVERSAL and deprecate. The relocated executable opened wxArtProvider.
A real selected-Perl dependency probe confirmed the inline class fallback.
The native QA probe uses explicit project Resources and Force Include
options, and separately checks normal open/close of wxButton and wxArtProvider.

The new branch-only workflow builds its own tarball and setup but never
publishes them. Native GUI and CLI tests must pass before any release decision.
The complete upstream-demo compatibility result must also be recorded separately.
