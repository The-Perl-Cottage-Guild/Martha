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

## Workflow controls at the top of the tab
The user reiterated the earlier request to put the full flow / Rebuild All
controls at the top of the canvas. The _43 and first _44 layouts still had
these below the configuration. Move the whole action group immediately
below the existing project icon toolbar. Rebuild All, Open Output Folder,
the summary and Stop after this step form its top row; the six individual
actions and their status remain grouped below. Perl environment, startup
behavior, source and build settings follow; the log still expands at bottom.
No event bindings or build-state policy changed. The native publisher check
now asserts these real coordinates at first paint, after tab switching and
after resizing, in addition to overlap and log-height checks.
A 1250x1000 Xvfb GTK geometry/screenshot probe passed 15/15 assertions;
this is not a substitute for Windows default/compact sizing qualification.

Both earlier Windows requalification runs ended red: the CLI and NHC PE
icon extraction observed the default-looking RGB (252,252,252), rather than
the prescribed color. The NHC fixture reached fresh EXE/setup and retained
identity for round 1 before the icon check stopped it. The _44 upstream demo
now built and matched all 100 Windows source inventory entries in portable
and installed copies; the installed wxButton named main-window check was
still red. These remain independent qualification failures, not resolved by
the layout patch.
