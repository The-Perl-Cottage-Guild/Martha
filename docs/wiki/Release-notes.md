# Martha release notes

## 0.005_29

- Show the exact Martha version in output, including copied logs. Run
  `martha --version` from the shell to check the installed release.
- Enable **Verbose Martha diagnostics** under **Config → Preferences** for
  more detail when tracking down build and runtime problems.

## 0.005_28

- Import a local directory with **Browse Folder…**. Martha copies it into a
  new project folder and looks for the Perl entry point there.
- Dependencies that satisfy the project requirements appear as **Found**.
  **Reinstall checked dependencies** makes those rows selectable. Turning
  it off clears those selections.

## 0.005_27

- Fix **Save and Use** so named Perl profiles and their selected DLLs
  are saved. If saving fails, the dialog keeps the edits for retry.

## 0.005_26

- Register and verify multiple Strawberry Perl installations and pick one
  from the packaging screen.
- Switch between Release and Console diagnostics configurations. Each can
  use a different Perl and separate outputs.
- Reuse DLL choices from a named Perl installation. Project DLLs remain
  editable under Shared Libraries.
- Open moved projects with relative paths where available. Review saved
  Makefiles and Inno scripts after moving the project.
- Use the smaller CPAN test archive. Install Inno Setup separately to
  compile Windows installers.

See the [installation instructions](Home.md) and [release history](../../Changes).
