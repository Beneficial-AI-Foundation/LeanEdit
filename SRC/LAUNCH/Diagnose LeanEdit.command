#!/bin/zsh
# Start this specific build without going through application activation.
# The log contains startup diagnostics, not document text.
set -u
editor_diag_dir="${0:A:h}"
editor_diag_app="$editor_diag_dir/LeanEdit.app/Contents/MacOS/LeanEdit"
editor_diag_log="$editor_diag_dir/LeanEdit-startup.log"
if [[ ! -x "$editor_diag_app" ]]; then
    print -r -- "LeanEdit.app must be beside this launcher."
    read -r '?Press Return to close.'
    exit 1
fi
{
    print -r -- "LeanEdit desktop startup diagnostic"
    /bin/date -u
    print -r -- "Executable: $editor_diag_app"
    "$editor_diag_app" --version
    /usr/bin/sw_vers
} > "$editor_diag_log" 2>&1
print -r -- "Starting LeanEdit directly."
print -r -- "Log: $editor_diag_log"
print -r -- "If the editor opens, you can use it normally."
print -r -- "If it hangs or fails, tell me; the log is saved automatically."
LEANEDIT_DIAGNOSTICS=1 "$editor_diag_app" >> "$editor_diag_log" 2>&1
editor_diag_exit=$?
print -r -- "Process exit status: $editor_diag_exit" >> "$editor_diag_log"
/bin/cat "$editor_diag_log"
read -r '?Press Return to close this Terminal window.'
exit "$editor_diag_exit"
