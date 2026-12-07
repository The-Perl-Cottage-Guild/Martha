import hashlib
from pathlib import Path
import subprocess
import sys

from pywinauto import Desktop, mouse, timings

project = Path("roundtrip").resolve()
perl = r"C:\martha-perl\perl\bin\perl.exe"
source = project / "app.pl"
launcher = project / "check-return.cmd"
launcher.write_text(
    f'@echo off\n"{perl}" "%~dp0app.pl"\n'
    'if errorlevel 1 exit /b 1\necho Shell is still open\n',
    encoding="ascii",
)

def exercise(caption, expected, keyboard):
    with subprocess.Popen(
        ["cmd.exe", "/d", "/c", str(launcher)], stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, text=True,
    ) as shell:
        frame = Desktop(backend="win32").window(title="Martha round trip")
        try:
            frame.wait("visible enabled", timeout=25)
            assert frame.style() & 0x00C00000 == 0x00C00000, "Missing WS_CAPTION"
            assert frame.style() & 0x00080000, "Missing WS_SYSMENU"
            frame.set_focus()
            origin = frame.rectangle()
            title = (origin.left + 85, origin.top + 14)
            mouse.press(coords=title)
            try:
                mouse.move(coords=(title[0] + 64, title[1] + 48))
            finally:
                mouse.release(coords=(title[0] + 64, title[1] + 48))
            assert frame.rectangle() != origin, "The title-bar drag did not move the example"

            status = frame.child_window(title="Ready", class_name="Static").wrapper_object()
            button = frame.child_window(title=caption, class_name="Button").wrapper_object()
            if keyboard:
                button.set_focus()
                button.type_keys("{SPACE}")
            else:
                button.click_input()
            timings.wait_until(10, 0.2, status.window_text, value=expected)
            print(f"{caption} | Ready -> {expected} | window moved", flush=True)
            if keyboard:
                frame.type_keys("%{F4}", set_foreground=False)
            else:
                frame.close()
            output, _ = shell.communicate(timeout=15)
            assert shell.returncode == 0 and "Shell is still open" in output, output
            print(output, flush=True)
        finally:
            if shell.poll() is None:
                if frame.exists(timeout=1):
                    frame.close()
                try:
                    shell.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    shell.kill()

exercise("Click me", "Button clicked", keyboard=False)
source.write_bytes(source.read_bytes().replace(b"Button clicked", b"My handler survived"))
original = hashlib.sha256(source.read_bytes()).hexdigest()
subprocess.run([sys.executable, "qa/designer.py", "revise"], check=True, timeout=90)
assert hashlib.sha256(source.read_bytes()).hexdigest() == original
exercise("Try it again", "My handler survived", keyboard=True)
print("Handwritten app.pl SHA-256:", original)
