# Martha setup for Windows

The setup EXE installs the bundled App::Martha distribution into an existing x64 Strawberry Portable environment with working wxPerl and cpanm. Choose the extracted folder containing portableshell.bat. Run setup as the Windows user who owns the portable tree.

Setup activates that tree, runs its Perl and cpanm against the included archive with distribution tests enabled, and verifies the installed version and module path. CPAN access may be needed to install missing dependencies. The Start menu and optional desktop shortcut open Martha with this Perl. Running setup again can select a different environment. The previous tree retains its Perl modules. Uninstall removes the launchers and shortcuts.

## Build

Install Inno Setup 6.7.4. With its ISCC.exe available in PATH, run this command at the root of this repository.

    ISCC.exe packaging\windows\Martha.iss

The recipe takes App-Martha-0.005_11.tar.gz from the repository root. Its SHA-256 is a4c741c784311345aa83d329f590b328e9a00562dc63335905bc3a5291a15ea9. The resulting executable is dist\Martha-Setup-0.005_11-x64.exe.

## Unattended verification

Run this command from cmd.exe, substituting a portable wxPerl directory on your machine.

    start /wait "" Martha-Setup-0.005_11-x64.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /PERLROOT="G:\Perls\My portable Perl" /LOG="%TEMP%\martha-setup.log"
    echo %ERRORLEVEL%

A successful installation exits with 0. Build and test output is saved under %LOCALAPPDATA%\Martha\Logs. Open Martha from the Start menu to verify the GUI.
