#!/bin/sh
set -eu
cd "$(dirname "$0")"
if ! command -v python3 >/dev/null; then
    echo "Install Python 3.10 or later with venv and pip, then run this again." >&2
    exit 1
fi
exec python3 start.py "$@"
