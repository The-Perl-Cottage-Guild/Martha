# App::Martha

## Edit project files

Open **Config → Optional Tools** to install or open Kephra in the Strawberry
Perl running Martha. **Refresh** detects copies installed with `cpanm Kephra`.
App::Pvim is installed with Martha. It opens in a console window.

Choose an editor in **Config → Preferences → Default text editor**. Use
**Edit Source** on Package Application, **Edit Makefile** on Makefile,
or **Edit Script** on Inno Setup. Save in the editor before building.

Martha packages wxPerl applications on Windows. Start with [PGDEM](https://github.com/The-Perl-Cottage-Guild/pcdem) to select Strawberry Perl with wxPerl and the packaging tools.

This preview includes the rose icon, project save protection, module choices in Always Include, and the Generate, Edit, and Run Makefile workflow. User testing on native Windows produced an NHC Advisory Explorer EXE. Inno Setup testing is pending.

From the selected Strawberry Perl shell, run:

    perl -S cpanm --reinstall https://raw.githubusercontent.com/The-Perl-Cottage-Guild/Martha/a8913029a97779dc9dfc5536a54e53e8fe9df8a6/App-Martha-0.005_07.tar.gz

[Companion project documentation](https://github.com/The-Perl-Cottage-Guild/pcdem/blob/main/docs/wiki/Home.md)

## Portable Strawberry Perl and packaging history

The community Strawberry Perl portable wxPerl ZIPs include Wx and wxWidgets, with a PDL edition available. Extract the ZIP and start `portableshell.bat` to work in that Perl. See the standalone Strawberry workflow for Martha's environment selection and packaging prerequisites. Mark Dootson's earlier Citrus Perl and Cava workflow also paired a wxPerl development environment with an application packager. Dootson also authored `wxpar`, the tool Martha uses to build the PAR executable. [Portable wxPerl ZIPs](https://github.com/oodler577/Perl-Dist-Strawberry/wiki/Portable-wxPerl-build-and-release) · [Martha standalone Strawberry workflow](https://github.com/The-Perl-Cottage-Guild/Martha/blob/standalone-strawberry/README.md) · [Citrus Perl and Cava recovery guide](https://github.com/oodler577/Cava-Packager-2/wiki/Citrus-Perl-and-Cava) · [Original wxpar documentation](https://metacpan.org/release/MDOOTSON/Wx-Perl-Packager-0.27/view/bin/wxpar)
