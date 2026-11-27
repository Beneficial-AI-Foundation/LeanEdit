# Local Tcl/Tk build dependency

`tcltk-9.0.4/` was moved into this dependency layout from the existing workspace's
`CODEX_LEAN/dist/Editor.app/Contents/Frameworks`. That old `Editor.app` was only
a runtime container, not a complete application. No network download was used.

Keep this directory when deleting `dist/`, `.leanedit-build/`, `tmp/`, or
`.leanedit-build/native/`. The build now reads it by default and verifies the
presence of both dynamic libraries and all three resource directories.

`runtime-sha256.json` records every runtime file's SHA-256 checksum.
Tcl and Tk license notices and Tcl headers remain in `SRC/NATIVE/vendor/`.
Both libraries are packaged with the app, so end users need no Tcl/Tk install.
The large runtime tree is excluded from Git; include it separately when copying
this workspace to another machine, or supply `--tk-bundle` to the app builder.
