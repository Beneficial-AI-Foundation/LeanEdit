#!/bin/zsh
# Show diagnostics in Terminal only. Never create an automatic log file.
set -u
editor_diag_dir="${0:A:h}"
editor_diag_app="$editor_diag_dir/LeanEdit.app/Contents/MacOS/LeanEdit"
if [[ ! -x "$editor_diag_app" ]]; then
    print -r -- "LeanEdit.app must be beside this launcher."
    exit 1
fi
print -r -- "Starting LeanEdit directly; no diagnostic file will be written."
"$editor_diag_app" --version
"$editor_diag_app"
editor_diag_exit=$?
print -r -- "Process exit status: $editor_diag_exit"
read -r '?Press Return to close this Terminal window.'
exit "$editor_diag_exit"
