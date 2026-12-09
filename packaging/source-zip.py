#!/usr/bin/env python3
"""Repackage Martha's source distribution for ZIP users, without regenerating it.

Usage: python3 packaging/source-zip.py App-Martha-VERSION.tar.gz App-Martha-VERSION.zip
"""
import argparse
import stat
import tarfile
import tempfile
import zipfile
from pathlib import Path, PurePosixPath


def write_zip(archive, destination):
    with tarfile.open(archive, "r:gz") as source, zipfile.ZipFile(destination, "w") as output:
        for member in sorted(source, key=lambda entry: entry.name):
            path = PurePosixPath(member.name)
            if path.is_absolute() or ".." in path.parts:
                raise ValueError(f"Unexpected archive path: {member.name}")
            if member.isdir():
                name = member.name.rstrip("/") + "/"
                kind, method, data = stat.S_IFDIR, zipfile.ZIP_STORED, b""
            elif member.isfile():
                name = member.name
                kind, method = stat.S_IFREG, zipfile.ZIP_DEFLATED
                with source.extractfile(member) as input_file:
                    data = input_file.read()
            else:
                raise ValueError(f"Unsupported archive member: {member.name}")

            # A fixed ZIP timestamp and explicit Unix attributes keep the output
            # independent of the local timezone and the build host's filesystem.
            item = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            item.create_system = 3
            item.external_attr = ((kind | member.mode) << 16) | (0x10 if member.isdir() else 0)
            output.writestr(item, data, compress_type=method, compresslevel=9)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, help="input .tar.gz distribution")
    parser.add_argument("output", type=Path, help="output source .zip")
    args = parser.parse_args()
    if args.archive.resolve() == args.output.resolve():
        parser.error("Choose a different output file from the input archive")
    with tempfile.TemporaryDirectory(dir=args.output.parent) as scratch:
        candidate = Path(scratch) / "source.zip"
        write_zip(args.archive, candidate)
        candidate.replace(args.output)


if __name__ == "__main__":
    main()
