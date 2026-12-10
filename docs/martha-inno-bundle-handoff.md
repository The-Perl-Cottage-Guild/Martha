# Martha private Inno Setup compiler bundle handoff

## Inno Setup → About

When a private compiler bundle is included, add an **About** sub-tab immediately after **Branding** inside Martha’s **Inno Setup** tab. Resolve bundle metadata from the compiler bundle next to the running Martha installation. Display the version from that metadata. Credit Jordan Russell and Martijn Laan using the copyright lines from the matching release. Link to the [official Inno Setup website](https://jrsoftware.org/inno-setup/).

Add **View License**. Open the complete, unmodified `LICENSE.TXT` shipped in that compiler bundle. Resolve the file relative to the bundle at runtime. The button must work offline after the Martha folder moves.

Preserve the original copyright notices and website addresses embedded in redistributed binaries. Ship applicable notices for the matching support files. Carry forward the exact upstream license and notices each time the bundle version changes.

[Inno Setup 6.5.4 license](https://github.com/jrsoftware/issrc/blob/is-6_5_4/license.txt) · [Upstream FAQ](https://jrsoftware.org/inno-setup/faq)

## Compiler selection

Remove the compiler path and Browse controls from the Inno Setup project form. Use the existing **Config → Preferences** compiler setting as an optional global override. Accept an explicit path to a valid `ISCC.exe`. With the setting blank, use the bundled compiler when present, then fall back to normal installed-compiler discovery. Resolve the bundled compiler relative to Martha so automatic selection survives relocation. Show the compiler path and version in the build log.

## Acceptance on Windows

1. Move the complete Martha folder to a different path, with spaces in the destination, then disconnect Windows from the network.
2. Launch the relocated copy and open **Inno Setup → About**. Confirm **About** sits immediately after **Branding**. Compare the displayed version with the version of the compiler in that same folder. Check the credits and official website address against the release.
3. Click **View License**. Confirm it opens the full license from the relocated bundle. Compare its SHA-256 with the original license shipped by upstream for that version.
4. With the global override blank, build from the relocated folder and confirm the log identifies the bundled compiler. Set a valid external compiler in Preferences and confirm the next build uses it. Clear the override and confirm automatic selection returns.
5. Inspect the distributed support files for their matching notices. Repeat these checks after any compiler bundle update.
