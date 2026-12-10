#!/bin/sh
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
export PYTHONDONTWRITEBYTECODE=1
python3 "$HERE/test_script.py"
if [ -n "${PYTHON27:-}" ]; then
  "$PYTHON27" "$HERE/test_script.py"
else
  echo "NOT CHECKED: Live 10 runs Python 2.7; set PYTHON27 to a 2.7 interpreter (PyPy 2.7 works)."
  exit 3
fi
