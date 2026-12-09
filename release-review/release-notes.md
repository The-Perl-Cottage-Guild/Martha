Martha 0.005_11 is a wxPerl GUI helper for packaging Windows applications. This release adds a Windows setup wizard for the existing 0.005_11 Perl distribution.

### Windows setup

Download **Martha-Setup-0.005_11-x64.exe** and select your extracted wxPerl-enabled Strawberry Portable folder (the folder containing `portableshell.bat`). Setup uses that Perl's own cpanm, runs the distribution tests, and creates a Martha Start menu shortcut. A desktop shortcut is optional. Missing Perl dependencies may require internet access. PGDEM is optional.

The setup EXE is unsigned. Uninstalling the launcher removes its shortcuts. Modules installed by cpanm remain in the selected Perl.

### Install from a Strawberry Perl shell

```cmd
perl -S cpanm https://github.com/The-Perl-Cottage-Guild/Martha/releases/download/v0.005_11/App-Martha-0.005_11.tar.gz
martha
```

**App-Martha-0.005_11.zip** contains the same Perl distribution as the tarball and can be extracted in Explorer. To install from the extracted distribution directory, run `perl -S cpanm .` in your intended Strawberry environment. **SHA256SUMS** lists the hashes of the setup EXE and both distribution archives.
