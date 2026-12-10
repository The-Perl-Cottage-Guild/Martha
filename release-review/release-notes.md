## Martha 0.005_14 for Windows

- **Dependency Install Output** can stop a running cpanm build. Closing the window stops the build and closes the dialog. **Stop Build** stops it and keeps the log available to copy.
- **Review Dependencies → Build Dependencies** offers verbose output (on by default), an option to skip distribution tests, and reinstall for explicitly selected eligible installed dependencies.
- Martha recognizes `Wx::TextDropTarget` in wxPerl's DND extension and keeps it out of the CPAN install list.
- The Inno Setup 6.5.4 bundle, Publisher preferences, and signing helper are included.

Run **Martha-Setup-0.005_14-x64.exe** and select the extracted wxPerl Strawberry Portable folder containing `portableshell.bat`. The setup EXE is unsigned.

The ZIP and tar.gz contain the same Perl distribution. Install the tarball from your activated Strawberry shell:

```cmd
perl -S cpanm https://github.com/The-Perl-Cottage-Guild/Martha/releases/download/v0.005_14/App-Martha-0.005_14.tar.gz
```

To install from the ZIP, extract it, enter the extracted distribution directory, and run `perl -S cpanm .`.
