## 0.005_17

- Install or open Kephra from Config → Optional Tools.
- Choose the editor for Perl source, Makefiles, and Inno Setup scripts.
- App::Pvim 0.1.18 or newer installs with Martha.

Martha packages wxPerl applications on Windows. Start with [PGDEM](https://github.com/The-Perl-Cottage-Guild/pcdem) to select Strawberry Perl with wxPerl and the packaging tools.

This preview includes the rose icon, project save protection, module choices in Always Include, and the Generate, Edit, and Run Makefile workflow. User testing on native Windows produced an NHC Advisory Explorer EXE. Inno Setup testing is pending.

From the selected Strawberry Perl shell, run:

    perl -S cpanm --reinstall https://raw.githubusercontent.com/The-Perl-Cottage-Guild/Martha/a8913029a97779dc9dfc5536a54e53e8fe9df8a6/App-Martha-0.005_07.tar.gz

[Companion project documentation](https://github.com/The-Perl-Cottage-Guild/pcdem/blob/main/docs/wiki/Home.md)

Source commit: 87c7a6d95cb5712e0257294799ec7bdd502e7e10
