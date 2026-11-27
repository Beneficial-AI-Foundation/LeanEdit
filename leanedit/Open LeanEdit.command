#!/bin/zsh
# Force LaunchServices to launch this bundle, rather than activate a stale instance.
set -u
editor_launch_dir="${0:A:h}"
editor_launch_app="$editor_launch_dir/LeanEdit.app"
if [[ ! -d "$editor_launch_app" ]]; then
    print -r -- "LeanEdit.app must be beside this launcher."
    read -r '?Press Return to close.'
    exit 1
fi
if /usr/bin/open -n "$editor_launch_app"; then
    print -r -- "Requested a new LeanEdit instance through LaunchServices."
    print -r -- "Startup log: $editor_launch_dir/LeanEdit-Finder-startup.log"
else
    print -r -- "LaunchServices could not launch LeanEdit."
    read -r '?Press Return to close.'
    exit 1
fi
