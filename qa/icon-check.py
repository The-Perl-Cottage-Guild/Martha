import os
from random import Random
from pathlib import Path
import shutil
import subprocess

from PIL import Image, ImageDraw
from pywinauto import Desktop, timings

checkout = Path.cwd()
project = checkout / "Icon Proof"
shutil.copytree("share/roundtrip", project)
icon = project / "Artwork.ico"
# Include a detailed 256-pixel layer so this exercises a growing PE shell.
image = Image.frombytes("RGB", (256, 256), Random(549).randbytes(256 * 256 * 3))
ImageDraw.Draw(image).rectangle((80, 80, 176, 176), fill="#cb2979")
image.save(icon, sizes=[(32, 32), (48, 48), (256, 256)])
source = project / "app.pl"
source.write_bytes(b"use Wx::Perl::Packager;\n" + source.read_bytes())
build = project / "build.cmd"
build.write_text(r"""@echo off
call C:\martha-perl\portableshell.bat /SETENV
perl -MWx -MPAR::Packer -MWx::Perl::Packager -e "print qq(Perl $^X / Wx $Wx::VERSION / PAR::Packer $PAR::Packer::VERSION / Wx::Perl::Packager $Wx::Perl::Packager::VERSION\n)"
call wxpar --gui -I . -o proof.exe app.pl
""")
subprocess.run(["cmd", "/d", "/c", "build.cmd"], cwd=project, check=True, timeout=300)
exe = project / "proof.exe"
before = exe.read_bytes()
subprocess.run([
    r"C:\martha-perl\perl\bin\perl.exe", "-Ilib", "-MApp::Martha::ExeIcon",
    "-e", "App::Martha::ExeIcon::apply(@ARGV)",
    str(exe), str(icon), str(checkout / "rcedit.exe"),
], check=True, timeout=60)
after = exe.read_bytes()
assert after.endswith(b"\nPAR.pm\n") and before != after
powershell = r"""
Add-Type -AssemblyName System.Drawing
$icon = [Drawing.Icon]::ExtractAssociatedIcon((Resolve-Path 'proof.exe').Path)
if (!$icon) { throw 'Windows could not extract the icon' }
$bitmap = $icon.ToBitmap()
$pixel = $bitmap.GetPixel([int]($bitmap.Width/2), [int]($bitmap.Height/2))
# Windows can round color channels when converting the extracted icon to a bitmap.
if ($pixel.A -lt 250 -or [Math]::Abs($pixel.R - 203) -gt 2 -or
    [Math]::Abs($pixel.G - 41) -gt 2 -or [Math]::Abs($pixel.B - 121) -gt 2) {
    throw "Unexpected icon color $pixel"
}
Write-Output "Windows extracted the expected icon color $pixel"
"""
subprocess.run(["powershell", "-NoProfile", "-Command", powershell], cwd=project, check=True, timeout=30)
os.environ["PATH"] = str(Path(os.environ["SystemRoot"]) / "System32")
app = subprocess.Popen([str(exe)], cwd=project)
try:
    frame = Desktop(backend="win32").window(title="Martha round trip")
    frame.wait("visible", timeout=45)
    status = frame.child_window(title="Ready", class_name="Static").wrapper_object()
    frame.child_window(title="Click me", class_name="Button").click()
    timings.wait_until(15, 0.2, status.window_text, value="Button clicked")
    print("Packed application opened and handled a button click.")
    frame.close()
    assert app.wait(timeout=20) == 0
finally:
    if app.poll() is None:
        app.kill()
        app.wait()
