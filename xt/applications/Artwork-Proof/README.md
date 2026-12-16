# Artwork Proof

Inspect artwork for an application or installer before choosing it in Martha. This single Perl script uses core modules and wxPerl. It opens images read-only and keeps rotation, zoom and backgrounds in memory. It does not create ICO files.

## Try it

Run `perl artwork-proof.pl` for a built-in sunset badge with translucent edges. Use **Open** (Ctrl+O) to select one or several PNG, JPEG or BMP files. You can also pass paths on the command line.

```cmd
perl artwork-proof.pl "C:\My Art\logo.png" "C:\My Art\header.jpg"
```

- Use **Previous** and **Next** to review the selected images.
- **Fit** shows the whole image. **100%** uses one display unit per source pixel. Zoom in and drag the image to inspect details.
- Hover over a pixel for its position, RGB hex code and opacity. The readout uses the original pixel values in the current orientation, before compositing.
- **Rotate** turns the current preview clockwise and returns to Fit. **Matte** cycles between checks, white and dark grey to expose unwanted halos.
- The bottom strip shows aspect-preserving previews at 16, 24, 32, 48 and 64 pixels. These are simulations, not images extracted from a compiled EXE.
- **File → Show sample** (Ctrl+T) restores the built-in badge.

## Acceptance checks

1. Run `perl artwork-proof.pl --self-test` for display-independent checks of the image planes, fit, crop and pixel mapping.
2. With Wx and a desktop, run `perl artwork-proof.pl --smoke-test`. The window should paint, turn the badge clockwise, change backgrounds, redraw at 100% and exit successfully.
3. In Martha, import this directory and select `artwork-proof.pl`. Compare Run Perl Source, Run EXE, an extracted ZIP and the installed application. The sample needs no accompanying files.
4. Check the sample reports 320 x 256 and alpha. Rotate once for 256 x 320. The background outside the disc should change with Matte. All five previews should remain visible.
5. Open two images from a folder with spaces. Navigate back and forth, zoom and pan. Cancel a new Open dialog and verify the current picture stays visible. Original files must remain unchanged.

