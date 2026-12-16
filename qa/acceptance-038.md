# Martha 0.005_38 development acceptance checkpoint

Base: 0.005_37 commit 9d1cf63dfa05cd6a7fb732ab704b4bccd8ce7dab.
The scope is project/control availability, branding path normalization,
installer launch defaults, preview rendering, and installer layout.

## Verified before submission

- Portable regression suite: 25 test files, 379 assertions.
- Actual wxPerl frame through Xvfb: 45 checks in qa/branding-check.pl,
  including blank startup, folder-only imports, source selection, blocked
  navigation and synthetic clicks, dependent checkboxes, conversion and
  inheritance, saving/reopening a legacy project, generated ISS directives
  and Finish flags, invalidation on branding changes, busy and reset.
- The .wxg file is valid XML. The native notebook has no individual page
  enable API. Unavailable pages are visibly labeled, their content is
  disabled, and navigation is guarded through both events and methods.
- The standalone Martha installer retains postinstall/skipifsilent with no
  unchecked flag.

## Native acceptance

The development-windows-038 workflow builds, checks, installs and exercises
the actual distribution on Windows with both supported portable Perl trees.
Interactive acceptance should include keyboard navigation, scaling and the
installer Finish page with custom welcome/header images.

The previous 0.005_37 Windows run 49669489464 passed source distribution
and installed the candidate, but NHC Explorer's native dependency scan
blocked at multiple distinct files with the same DLL basename (GCC runtime
libraries). Do not bypass that safety check or claim the NHC packaging path
is certified until the competing runtime versions are investigated.
This is an outstanding review action outside the control-state correction.
