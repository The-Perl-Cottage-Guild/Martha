# Martha 0.005_46 tab appearance test candidate

User requested more pronounced tabs after approving the quiet gold border.
Keep native Wx::Notebook and MarthaProjectNotebook navigation. Use one
point larger bold captions, native padding if supported, and matching
single-color muted-bronze 20 logical pixel pictograms. Every tab remains
labeled. Apply to Package Application/Makefile/Inno Setup, Installer/Branding,
and Dependency Provenance's Perl dependencies/Shared libraries. Restore each
page's original font after notebook font assignment; an initial GTK preview
showed why this is necessary (inherited bold captions made content clip).
The corrected preview has bold tabs and original ordinary content.
No changes to project state or packaging, colors of native controls, border
treatment, or availability policy. Native tab text/spacing may differ
according to platform and DPI.

Actual local GTK screenshot verified, 133/133 tab/accent checks including
nested tabs and provenance, 13/13 targeted layout checks, 443/443 source
and distribution tests. New native qualification workflow produces testing
artifacts only. Continue tracking the unresolved separate EXE branding and
upstream Wx::Demo window-launch checks.
