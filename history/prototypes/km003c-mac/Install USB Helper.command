#!/bin/bash
set -euo pipefail
if [[ "$(/usr/bin/uname -s)" != Darwin ]]; then echo 'Run this setup on a Mac.'; exit 1; fi
if [[ -x "$HOME/.cargo/bin/offline-log" ]] || command -v offline-log >/dev/null || command -v km003c >/dev/null; then
  echo 'A KM003C USB helper is already installed.'
  exit 0
fi
if [[ -x "$HOME/.cargo/bin/cargo" ]]; then cargo="$HOME/.cargo/bin/cargo"
elif command -v cargo >/dev/null; then cargo=$(command -v cargo)
else echo 'Install Rust using https://rustup.rs/ and rerun this script.'; exit 1
fi
"$cargo" install --locked --git https://github.com/okhsunrog/km003c-rs.git --tag v0.4.0 --bin offline-log km003c-cli
