"""Build a self-contained desktop window and test the packaged executable."""

import os
import platform
import shutil
import subprocess
import sys
import tarfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
os.chdir(root)
system = platform.system()
machine = platform.machine().lower()
arch = {"amd64": "x86_64", "aarch64": "arm64"}.get(machine, machine)
name = f"DesktopTodo-{system}-{arch}"
dist = root / "dist"
app = dist / "DesktopTodo"

subprocess.run([
    sys.executable, "-m", "PyInstaller", "--noconfirm", "--windowed",
    "--name", "DesktopTodo", "--paths", ".", "--add-data", "desktop_todo/qml:qml",
    "--osx-bundle-identifier", "io.github.abirsahacode.desktop-todo",
    "desktop_todo/__main__.py",
], check=True)

if system == "Linux":
    # Keep Python and Qt, but use the desktop's own GTK, X11 and system
    # libraries. Bundling the build host's copies can require a newer glibc.
    host_libs = root / "build" / "host-libs"
    host_libs.mkdir(exist_ok=True)
    for lib in (app / "_internal").glob("lib*.so*"):
        if not lib.is_symlink() and not lib.name.startswith("libpython"):
            lib.replace(host_libs / lib.name)

if system == "Darwin":
    exe = app.with_suffix(".app") / "Contents/MacOS/DesktopTodo"
elif system == "Windows":
    exe = app / "DesktopTodo.exe"
else:
    exe = app / "DesktopTodo"

subprocess.run([str(exe), "--smoke-test"], check=True, timeout=90,
               env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"})

# Preserve macOS bundle symlinks and Linux executable permissions in transit.
if system == "Darwin":
    app = dist / "mac" / "DesktopTodo"
    app.mkdir(parents=True, exist_ok=True)
    shutil.copytree(dist / "DesktopTodo.app", app / "DesktopTodo.app",
                    symlinks=True, dirs_exist_ok=True)
shutil.copytree("docs/licenses", app / "licenses", dirs_exist_ok=True)
shutil.copy("LICENSE", app)
shutil.copy("docs/NOTICE.txt", app)
if system == "Windows":
    shutil.make_archive(str(dist / name), "zip", app.parent, app.name)
elif system == "Darwin":
    subprocess.run(["ditto", "-c", "-k", "--keepParent", str(app), str(dist / (name + ".zip"))],
                   check=True)
else:
    with tarfile.open(dist / (name + ".tar.gz"), "w:gz") as archive:
        archive.add(app, arcname=app.name)
print(f"Built and tested {name}")
