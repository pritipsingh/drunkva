#!/usr/bin/env bash
# Start the Drunkva backend. First run creates the venv and seeds a demo feed.
set -euo pipefail
cd "$(dirname "$0")"

if [ ! -d .venv ]; then
  echo "Creating .venv"
  python3 -m venv .venv
  .venv/bin/pip install --quiet --upgrade pip
  .venv/bin/pip install --quiet -r backend/requirements.txt
fi

cd backend
exec ../.venv/bin/python app.py
