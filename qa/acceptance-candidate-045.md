# Martha 0.005_45 visual test candidate

Based on the _44 workflow-layout candidate. The user requested tasteful
border colorization throughout Martha, explicitly rejecting a busy palette.
Use a single 2-logical-pixel (#B7A474) muted gold frame around the outer
notebook and each Martha-owned custom dialog, inspired by the yellow rose.
The frame surrounds every notebook page and nested tab exactly once.
No setup wizard, OS/combo/file dialogs, native controls, status palette,
or application behavior are recolored or replaced. The accent is decorative
and non-interactive; all existing controls retain their original parent.

Actual GTK Xvfb verification: 84/84 geometry, color, resize, disabled accent
and custom-dialog checks. About, Preferences and the general decision dialog
were exercised. X11 screenshots confirmed the exact gold pixel color on the
main window and About dialog; the screenshots are in the durable checkpoint.
Source and distribution each 443/443. The existing packaging layout check
remains in the Windows workflow; add the independent accent check.

The _44 Windows packaging-layout qualification passed its publisher GUI
fixture including top-workflow placement at first paint, switching tabs
and resizing. _44 overall Windows qualification remained red for the
independent EXE icon checks, and the full upstream demo still had a window
launch verification failure despite matching all 100 entries. This visual
candidate does not repair those defects.
