import os
from pathlib import Path
import shutil
import subprocess

from PIL import Image
from pywinauto import Application, timings

checkout = Path.cwd()
project = checkout / "Icon Proof"
shutil.copytree("share/roundtrip", project)
icon = project / "Artwork.ico"
Image.new("RGBA", (64, 64), "#cb2979").save(icon, sizes=[(32, 32), (48, 48)])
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
if ($pixel.R -ne 203 -or $pixel.G -ne 41 -or $pixel.B -ne 121) { throw "Unexpected icon color $pixel" }
Write-Output "Windows extracted the expected icon color $pixel"
"""
subprocess.run(["powershell", "-NoProfile", "-Command", powershell], cwd=project, check=True, timeout=30)
os.environ["PATH"] = str(Path(os.environ["SystemRoot"]) / "System32")
app = Application(backend="win32").start(f'"{exe}"', wait_for_idle=False)
try:
    frame = app.window(title="Martha round trip")
    frame.wait("visible", timeout=45)
    status = frame.child_window(title="Ready", class_name="Static").wrapper_object()
    frame.child_window(title="Click me", class_name="Button").click()
    timings.wait_until(15, 0.2, status.window_text, value="Button clicked")
    print("Packed application opened and handled a button click.")
    frame.close()
    app.wait_for_process_exit(timeout=20)
finally:
    if app.is_process_running():
        app.kill()
