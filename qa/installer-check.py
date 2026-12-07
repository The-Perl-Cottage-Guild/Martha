import json
import os
from pathlib import Path
import shutil
import subprocess

from PIL import Image
from pywinauto import Desktop, timings

checkout = Path.cwd()
root = checkout / "Installer Project Space"
root.mkdir()
(root / "dist").mkdir()
(root / "application.pl").write_text("use Wx;\n")
shutil.copy2(checkout / "Icon Proof/proof.exe", root / "dist/proof.exe")
for name, color in (
    ("app_icon", "#cb2979"), ("setup_icon", "#b96118"),
    ("start_icon", "#18613d"), ("desktop_icon", "#224f86"),
    ("setup", "#b96118"),
):
    Image.new("RGB", (64, 64), color).save(root / f"{name}.ico")
Image.new("RGB", (164, 314), "#dd9966").save(root / "welcome.png")
Image.new("RGB", (64, 64), "#334488").save(root / "header.png")

perl = Path(r"C:\martha-perl\perl\bin\perl.exe")
env = os.environ.copy()
env["PATH"] = os.pathsep.join(str(Path(r"C:\martha-perl") / item) for item in (
    r"perl\site\bin", r"perl\bin", r"c\bin",
)) + os.pathsep + env["PATH"]
env["LOCALAPPDATA"] = str(root / "Metadata")
manifest = Path(env["LOCALAPPDATA"]) / "PCDEM"
manifest.mkdir(parents=True)
strawberry = perl.parents[2]
activation = strawberry / "qa-activate.cmd"
activation.write_text(r'@call "%~dp0portableshell.bat" /SETENV' + "\n", encoding="ascii")
tools = {"gmake": str(strawberry / "c/bin/gmake.exe")}
for tool in ("pp", "pp_autolink", "wxpar"):
    tools[tool] = str(next(strawberry.glob(f"perl/*/bin/{tool}.bat"), strawberry / f"perl/bin/{tool}.bat"))
environment_id = "30768665-fd2b-403c-9183-eee4526bc51c"
(manifest / "martha-environments.json").write_text(json.dumps({
    "schemaVersion": 1,
    "environments": [{
        "id": environment_id, "name": "PGDEM recipe 1a", "root": str(strawberry),
        "perl": str(perl), "activation": str(activation), "tools": tools,
        "toolchainBin": str(strawberry / "c/bin"), "readiness": {"perl": True, "wx": True, "packaging": True},
    }],
}), encoding="utf-8")
subprocess.run([
    str(perl), "qa/project-check.pl", str(checkout / "bin/martha"), str(root), environment_id,
], env=env, check=True, timeout=45)

iscc = Path(os.environ["ProgramFiles(x86)"]) / "Inno Setup 6/ISCC.exe"
if not iscc.is_file() or subprocess.check_output([
    "powershell", "-NoProfile", "-Command", f"(Get-Item -LiteralPath '{iscc}').VersionInfo.FileVersion",
], text=True).strip().startswith(("6.0.", "6.1.", "6.2.", "6.3.", "6.4.", "6.5.0", "6.5.1")):
    subprocess.run(["choco", "upgrade", "innosetup", "-y", "--no-progress"], check=True, timeout=360)
subprocess.run([str(iscc), str(root / "branding.iss")], check=True, timeout=180)
setup = checkout / "Martha Setup.exe"
shutil.move(root / "release" / setup.name, setup)
source = root.rename(checkout / "Artwork Offline")

recipient = checkout / "Clean Recipient"
os.environ["PATH"] = str(Path(os.environ["SystemRoot"]) / "System32")
powershell = Path(os.environ["SystemRoot"]) / "System32/WindowsPowerShell/v1.0/powershell.exe"
subprocess.run([
    str(setup), "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/TASKS=desktopicon",
    f"/DIR={recipient}", f"/LOG={checkout / 'recipient.log'}",
], check=True, timeout=120)
for name in ("start_icon", "desktop_icon"):
    assert (recipient / "branding" / f"{name}.ico").read_bytes() == (source / f"{name}.ico").read_bytes()

script = r"""
$ws = New-Object -ComObject WScript.Shell
$appname = 'Martha Branding Proof'
$start = Join-Path ([Environment]::GetFolderPath('Programs')) "$appname\$appname.lnk"
$desktop = Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) "$appname.lnk"
if (!(Test-Path $start) -or !(Test-Path $desktop)) { throw 'Missing shortcut' }
if (!$ws.CreateShortcut($start).IconLocation.Contains('\branding\start_icon.ico')) { throw 'Incorrect Start Menu icon' }
if (!$ws.CreateShortcut($desktop).IconLocation.Contains('\branding\desktop_icon.ico')) { throw 'Incorrect desktop icon' }
Write-Output 'Both Windows shortcuts refer to their installed icon files.'
"""
subprocess.run([str(powershell), "-NoProfile", "-Command", script], check=True, timeout=30)
app = subprocess.Popen([str(recipient / "proof.exe")], cwd=recipient)
frame = Desktop(backend="win32").window(title="Martha round trip")
try:
    frame.wait("visible", timeout=45)
    status = frame.child_window(title="Ready", class_name="Static").wrapper_object()
    frame.child_window(title="Click me", class_name="Button").click()
    timings.wait_until(15, 0.2, status.window_text, value="Button clicked")
    frame.capture_as_image().save(checkout / "installed-app.png")
    upgrade = subprocess.Popen([str(setup), f"/DIR={recipient}", f"/LOG={checkout / 'upgrade-canceled.log'}"])
    try:
        wizard = Desktop(backend="win32").window(title_re=r"Setup.*Martha Branding Proof.*")
        wizard.wait("visible", timeout=30)
        wizard.capture_as_image().save(checkout / "installer-welcome.png")
        wizard.post_message(0x0010)  # WM_CLOSE opens the confirmation dialog.
        confirm = Desktop(backend="win32").window(title="Exit Setup")
        confirm.wait("visible", timeout=15)
        confirm.child_window(title="Yes", class_name="Button").click()
        assert upgrade.wait(timeout=30) != 0
        assert app.poll() is None and frame.exists(), "Canceling setup stopped the running application"
    finally:
        if upgrade.poll() is None:
            upgrade.kill()
            upgrade.wait()
    frame.close()
    assert app.wait(timeout=20) == 0
    subprocess.run([
        str(setup), "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART",
        f"/DIR={recipient}", f"/LOG={checkout / 'upgrade-completed.log'}",
    ], check=True, timeout=120)
    print("Installed application responded. Upgrade canceled with application open and succeeded after exit.")
finally:
    if app.poll() is None:
        app.kill()
        app.wait()
