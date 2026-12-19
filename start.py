"""First-run setup for an extracted source download."""
import os
from pathlib import Path
import subprocess
import sys
import venv


def main():
    if sys.version_info < (3, 10):
        raise SystemExit("Desktop Todo requires Python 3.10 or newer.")
    root = Path(__file__).resolve().parent
    os.chdir(root)
    runtime = root / ".desktop-todo-env"
    python = runtime / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
    if not python.exists():
        print("Creating a local Python environment…", flush=True)
        venv.create(runtime, with_pip=True)
    dependency = "PySide6-Essentials==6.12.1"
    marker = runtime / "dependency.txt"
    if not marker.exists() or marker.read_text() != dependency:
        print("Downloading the Qt runtime for first use…", flush=True)
        subprocess.run([str(python), "-m", "pip", "install", "--only-binary=:all:",
                        dependency], check=True)
        marker.write_text(dependency)
    return subprocess.call([str(python), "-m", "desktop_todo", *sys.argv[1:]])


if __name__ == "__main__":
    sys.exit(main())
