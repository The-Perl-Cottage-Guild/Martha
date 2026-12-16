# Field Notes

A single-file wxPerl editor for small, plain UTF-8 notes. The script builds its menus, controls and event handlers directly in Perl. It uses core Perl modules for file handling, text processing and tests. Only the windowed modes require Wx and a desktop session.

## Run

From this folder, use any of these commands.

```text
perl field-notes.pl
perl field-notes.pl "My notes.txt"
perl field-notes.pl --self-test
perl field-notes.pl --smoke-test
```

The headless test uses temporary files and returns a nonzero exit status on failure. The smoke test opens a window, searches the second line, replaces a selection, checks for unsaved changes and exits automatically. Run the same switches against the packaged executable. Check the exit status even if a hidden-console build displays no terminal output.

## Editing

- Use **Ctrl+N**, **Ctrl+O**, **Ctrl+S** and **Ctrl+Shift+S** for New, Open, Save and Save As.
- A star in the title indicates unsaved text. The status bar counts words, characters and lines.
- **Ctrl+F** focuses Find. Enter or **F3** advances to the next match and wraps. Find treats punctuation literally. Enable **Match case** for an exact match.
- **Ctrl+H** focuses the replacement field. **Replace** changes the matching selection, or selects the next match when the selection differs. **Replace all** acts immediately on the entire document. An empty replacement deletes matches.
- Standard undo, redo, clipboard and select-all commands are available from Edit.

New files use UTF-8 without a byte-order mark and the platform's normal line ending. Existing files retain their BOM preference and first line-ending style. Saving normalizes mixed endings to that first style. Invalid UTF-8 and NUL characters are rejected.

The editor stages saves beside the destination and compares its content digest before replacing it. If the file changed externally, use **Save As** with a different name. This check does not lock files against simultaneous writes. Avoid editing the same file from two programs at once.

## Martha acceptance checks

1. Import this directory or select `field-notes.pl`. Build an EXE using the default project settings. Run the headless and windowed checks from a working directory outside the source tree.
2. Type two lines containing accented letters, CJK text and an emoji. Save in a folder with spaces, close, and reopen. Confirm the text and word counts match.
3. Find text after the emoji and across successive lines. Try literal punctuation such as `.*` and replacement text such as `$1`. Check Match case and wraparound.
4. Edit the document, then try New, Open and Exit. Cancel each time and verify the unsaved text remains. Also choose to save a new document and cancel the file picker.
5. In a disposable copy, change the saved file externally while the editor holds unsaved changes. Save must refuse to replace the external edit. Use Save As and compare both files.
6. Create the ZIP and installer. Repeat the smoke test from the extracted and installed copies on a Windows machine without a development Perl environment. Verify the installed editor can save in Documents under a standard account.

