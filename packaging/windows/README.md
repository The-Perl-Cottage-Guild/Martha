# Martha setup for Windows

The setup EXE installs the bundled App::Martha distribution into an existing x64 Strawberry Portable environment with working wxPerl and cpanm. Choose the extracted folder containing portableshell.bat. Run setup as the Windows user who owns the portable tree.

Setup activates that tree, runs its Perl and cpanm against the included archive with distribution tests enabled, and verifies the installed version and module path. CPAN access may be needed to install missing dependencies. The Start menu and optional desktop shortcut open Martha with this Perl. Running setup again can select a different environment. The previous tree retains its Perl modules. Uninstall removes the launchers and shortcuts.

## Build

Install Inno Setup 6.7.4. With its ISCC.exe available in PATH, run this command at the root of this repository.

    ISCC.exe packaging\windows\Martha.iss

The recipe takes App-Martha-0.005_35.tar.gz from the repository root. The resulting executable is dist\Martha-Setup-0.005_35-x64.exe.

## Unattended verification

Run this command from cmd.exe, substituting a portable wxPerl directory on your machine.

    start /wait "" Martha-Setup-0.005_35-x64.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /PERLROOT="G:\Perls\My portable Perl" /LOG="%TEMP%\martha-setup.log"
    echo %ERRORLEVEL%

A successful installation exits with 0. Build and test output is saved under %LOCALAPPDATA%\Martha\Logs. Open Martha from the Start menu to verify the GUI.

## Sign a packaged application

Build the EXE and apply its final icon before signing. Run the helper in
PowerShell with Windows SDK SignTool and an Authenticode signing certificate
available in the current user's Personal certificate store. Use the certificate
thumbprint and an RFC 3161 timestamp server supplied by your signing provider.

```powershell
& (martha --signing-helper) `
    -Application .\dist\Example.exe `
    -SignedCopy .\release\Example.exe `
    -SignTool 'C:\path\to\signtool.exe' `
    -CertificateThumbprint $thumbprint `
    -TimestampServer $timestampServer
```

Create the output folder first. The helper writes a new EXE and prints a JSON
record with its SHA-256, publisher, certificate thumbprint, and timestamp
authority. Test the signed copy on Windows. For a signed installer, package
that copy and configure a named Inno Setup `SignTool` with
`SignedUninstaller=yes`. Verify Setup and its installed uninstaller as well.

**Config → Preferences → Default installer publisher** supplies the display
name in new Inno Setup previews. A project can enter its own **Publisher
override**. Regenerate a previous preview to apply a changed preference. The
signing certificate supplies the publisher that Windows verifies.

## Private Inno Setup compiler

The Windows release packages the unmodified Inno Setup 6.5.4 compiler and
matching support files in the installed App-Martha share directory. In
**Help → Inno Setup License**, Martha shows the compiler version from `bundle.json`
and the full local `LICENSE.TXT`. The dialog works offline
after moving the installed portable Strawberry Perl folder.

Set an optional absolute path to an external `ISCC.exe` in **Config →
Preferences**. Leave it blank to use the bundled compiler, with normal
installed-compiler discovery available in builds without the bundle.
Compiler selection applies to all projects. For an older project with its
own compiler path, enter that path once in Preferences if you still need it.
The build output shows the path and the compiler's version banner.

To reproduce the staged package, run `stage-inno-bundle.py` with the verified
6.5.4 upstream installer, its extracted program directory, the exact upstream
license from the 6.5.4 source tree, a directory of supplemental notices, and
`share/inno-setup` as the destination. Stage it before running `dzil build`.
The script records the installer, compiler and support-file SHA-256 hashes.

- Base release, license and LZMA SDK notices (`Components/Lzma2/7zC.txt` and `lzma.txt`) come from [Inno Setup 6.5.4](https://github.com/jrsoftware/issrc/tree/is-6_5_4).
- 7-Zip 25.01 licenses and source come from the matching [Inno Setup fork](https://github.com/jrsoftware/is7z/tree/56202a4829ccafa6ef6002509e9024c93a511729). The bundle includes the source archive.
- The bzip2 license and zlib notice (`zlib-dll/zlib.h`) come from [Inno Setup's compression support](https://github.com/jrsoftware/iscompress/tree/6cd23a60d342c966a80e2aae85009172efdeca3e).
- The Pascal Script license comes from the [submodule commit pinned by Inno Setup 6.5.4](https://github.com/remobjects/pascalscript/tree/8ccfdbf63707a0756ee86f714e6cb9f4643bbdb7).

The four-part installer file version maps the Perl development version 0.005_35 to 0.0.5.35. This is a development acceptance release; interactive installer qualification is pending.
