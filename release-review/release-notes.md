## Martha 0.005_12 for Windows

- **Config → Preferences → Default installer publisher** sets the publisher used in Inno Setup. Leave the project's **Publisher override** blank to inherit it. Regenerate an existing installer preview after changing the publisher.
- **Windows signing helper.** Run `martha --signing-helper` in the portable Strawberry Perl shell to locate the installed PowerShell script. It signs a copy of a packaged application with an existing Authenticode certificate and verifies the result. See the [Windows packaging guide](https://github.com/The-Perl-Cottage-Guild/Martha/blob/v0.005_12/packaging/windows/README.md#sign-a-packaged-application).

Run **Martha-Setup-0.005_12-x64.exe** and select the extracted wxPerl Strawberry Portable folder that contains `portableshell.bat`. Setup uses that Perl and creates a Start menu shortcut. The setup EXE itself is unsigned.

The ZIP and tar.gz contain the same Perl distribution. To install from the tarball in your activated Strawberry Perl shell:

```cmd
perl -S cpanm https://github.com/The-Perl-Cottage-Guild/Martha/releases/download/v0.005_12/App-Martha-0.005_12.tar.gz
```

To install from the ZIP, extract it, enter the extracted distribution directory, and run `perl -S cpanm .`. SHA256SUMS covers all three files.
