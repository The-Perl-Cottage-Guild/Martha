## Martha 0.005_13 for Windows

- **Inno Setup → About**, beside Branding, shows the private Inno Setup 6.5.4 compiler version and upstream credits. **View License** opens the original license from the installed bundle, including offline after relocation.
- **Config → Preferences → Inno Setup compiler override** applies to every project. Leave it blank to use the bundled compiler automatically. Build output shows the compiler path and version.
- The installed Publisher preference and Windows signing helper remain available.

Run **Martha-Setup-0.005_13-x64.exe** and select the extracted wxPerl Strawberry Portable folder containing `portableshell.bat`. The Martha setup EXE is unsigned.

The ZIP and tar.gz contain the same Perl distribution, including the compiler, support files and notices. From the activated Strawberry Perl shell:

```cmd
perl -S cpanm https://github.com/The-Perl-Cottage-Guild/Martha/releases/download/v0.005_13/App-Martha-0.005_13.tar.gz
```

To install from the ZIP, extract it, enter the extracted distribution directory and run `perl -S cpanm .`.
