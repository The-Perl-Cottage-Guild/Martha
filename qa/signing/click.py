import subprocess
import sys
from pathlib import Path

from pywinauto import Desktop, timings

exe = Path(sys.argv[1]).resolve()
app = subprocess.Popen([str(exe)], cwd=exe.parent)
try:
    frame = Desktop(backend="win32").window(title="Martha round trip")
    frame.wait("visible", timeout=45)
    label = frame.child_window(title="Ready", class_name="Static").wrapper_object()
    frame.child_window(title="Click me", class_name="Button").click()
    timings.wait_until(15, 0.2, label.window_text, value="Button clicked")
    print(f"{exe}: Ready -> Button clicked")
    frame.close()
    if app.wait(timeout=20):
        raise RuntimeError("Example failed to close normally")
finally:
    if app.poll() is None:
        app.kill()
        app.wait()
