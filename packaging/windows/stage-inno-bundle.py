"""Stage the compiler and notices from the pinned Inno Setup 6.5.4 release."""

import argparse
import hashlib
import json
import shutil
from pathlib import Path

VERSION = "6.5.4"
INSTALLER_SHA256 = "fa73bf47a4da250d185d07561c2bfda387e5e20db77e4570004cf6a133cc10b1"
INSTALLER_BASE = "https://github.com/jrsoftware/issrc/releases/download/is-6_5_4"
NOTICE_NAMES = {
    "7zC.txt", "lzma.txt", "zlib.h", "bzip2-LICENSE.txt", "PascalScript-LICENSE.md",
    "7-Zip-License.txt", "7-Zip-copying.txt", "7-Zip-unRarLicense.txt", "7-Zip-source.tar.gz",
}
FILES = {
    "ISCC.exe", "ISCmplr.dll", "ISPP.dll", "ISPPBuiltins.iss", "Default.isl",
    "is7z.dll", "is7zxa.dll", "is7zxr.dll", "isbunzip.dll", "isbzip.dll",
    "islzma32.exe", "islzma64.exe", "islzma.dll", "isunzlib.dll", "iszlib.dll",
    "Setup.e32", "SetupLdr.e32", "SetupClassicIcon.ico", "ISetup.chm", "ISetup-dark.chm",
    "WizClassicImage.bmp", "WizClassicImage-IS.bmp",
    "WizClassicSmallImage.bmp", "WizClassicSmallImage-IS.bmp",
}


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installer", type=Path)
    parser.add_argument("compiler_dir", type=Path)
    parser.add_argument("upstream_license", type=Path)
    parser.add_argument("notices_dir", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()

    if sha256(args.installer) != INSTALLER_SHA256:
        parser.error("The installer SHA-256 does not match the pinned upstream release")
    license_file = args.compiler_dir / "license.txt"
    if license_file.read_bytes() != args.upstream_license.read_bytes():
        parser.error("The installed license does not match the exact upstream release")
    signed_support = {p.name for p in args.compiler_dir.glob("*.issig") if p.stem in FILES}
    licenses = {args.notices_dir / name for name in NOTICE_NAMES}
    needed = {args.compiler_dir / name for name in FILES | signed_support} | licenses
    if missing := sorted(path for path in needed if not path.is_file()):
        parser.error("Missing bundle input: " + ", ".join(map(str, missing)))

    dest = args.destination
    dest.mkdir(parents=True)
    for name in sorted(FILES | signed_support):
        shutil.copy2(args.compiler_dir / name, dest / name)
    shutil.copy2(license_file, dest / "LICENSE.TXT")
    shutil.copytree(args.compiler_dir / "Languages", dest / "Languages")
    (dest / "notices").mkdir()
    for name in sorted(NOTICE_NAMES):
        shutil.copy2(args.notices_dir / name, dest / "notices" / name)
    checksums = {p.relative_to(dest).as_posix(): sha256(p) for p in sorted(dest.rglob("*")) if p.is_file()}
    metadata = {
        "version": VERSION,
        "installer": f"{INSTALLER_BASE}/innosetup-{VERSION}.exe",
        "installerSha256": INSTALLER_SHA256,
        "sha256": checksums,
    }
    (dest / "bundle.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
