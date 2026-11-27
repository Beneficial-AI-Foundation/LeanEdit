# LeanEdit

LeanEdit is a native macOS text editor with application logic written in Lean,
compiled to C and then to an Apple silicon executable. Tcl/Tk supplies the
native desktop widgets. The current version is **1.2.1**.

Repository: [metegmark/LeanEdit](https://github.com/metegmark/LeanEdit).
Read the [user guide and verification report](LeanEdit.pdf), especially
Sections 3.2–3.6 for what is proved and what remains open.

## Features

- Multiple document windows, a live Window menu, split panes and explicit activation on editor clicks.
- Search and replacement, rectangular selections, indentation, paragraph filling, macros and undo.
- UTF-8 files with BOM/newline handling, save-conflict checks and atomic replacement.
- Local mode, enabled at startup under Preferences: blocks Shell and Print, uses a private clipboard and rejects remote-volume file access.
- Admission limits: 16 MiB files, 8 MiB editable UTF-8 text, four windows, two panes per window, bounded undo, macros and shell output.

Local mode is an application policy. Other programs and cloud-sync services
remain outside it. Resource limits reject oversized requests but do not reserve
RAM or establish whole-application crash freedom.

## Source layout

| Path | Contents |
| --- | --- |
| `leanedit/LeanEdit.lean` | Application logic |
| `leanedit/LeanEditProofs.lean` | Formal proofs importing the application |
| `leanedit/bridge.c` | Native macOS/Tcl/Tk bridge and bounded file IO |
| `leanedit/resource_guard.tcl` | Clipboard and text-widget admission policy |
| `leanedit/verification.json` | Theorem inventory and verified source hashes |
| `leanedit/assets/` | Application icon source |
| `vendor/` | Runtime dependency instructions and checksum manifest |
| `LeanEdit.tex`, `LeanEdit.pdf` | Manual source and rendered manual |
| `rebuild.py` | Complete build and verification workflow |

Generated apps belong in `dist/`; build state in `.leanedit-build/`; temporary
files in `tmp/`; generated C in `leanedit/generated/`. These are excluded from Git.
Private conversation records and historical workspace archives are not published.

## Build and verify

Build on Apple silicon macOS with Python 3 and Pillow, Apple Command Line Tools,
Lean **4.35.0-rc3**, Homebrew GMP and libuv static libraries, and LaTeX/latexmk.
The application targets macOS 14 or later. The toolchain defaults to
`~/.elan/toolchains/leanprover--lean4---v4.35.0-rc3`.

The Tcl/Tk **9.0.4** runtime is an external build dependency, not included in Git.
Provide `vendor/tcltk-9.0.4/` containing `libtcl9.0.dylib`, `libtcl9tk9.0.dylib`,
`_tcl_data/`, `_tk_data/` and `tcl9/`; see [vendor/README.md](vendor/README.md).
The completed app bundles these dependencies and needs no build tools to run.

```sh
python3 rebuild.py
```

This runs process-guard tests, compiles Lean and C, runs native tests, signs and
verifies the app, creates the ZIP, checks every theorem and its axiom dependencies,
and compiles the manual. If a local `answers.tex` exists, it also rebuilds that
private conversation PDF. Temporary files stay in the workspace.

Save work and quit the target app before replacing it. The build refuses to
replace a running app or treat unavailable process inspection as proof it stopped.
To create a separate app without replacing an existing one:

```sh
python3 rebuild.py --stage-only
```

The new release path is recorded in `.leanedit-build/last-staged-release.txt`.
The normal output is `dist/LeanEdit.app`, with `Open LeanEdit.command`,
`Diagnose LeanEdit.command` and `LeanEdit-AppleSilicon.zip` beside it.
The prepared 1.2.1 workspace release is in `dist/LeanEdit-1.2.1/`; older apps
remain untouched when process inspection is unavailable.

To override the runtime or toolchain for an app-only build:

```sh
python3 leanedit/build.py --tk-bundle /path/to/runtime --toolchain /path/to/toolchain --stage-only
```

Set `LEANEDIT_LEAN` to an alternate Lean binary for proof checking.

## Verification

Version 1.2.1 passes **108 native assertions**, **9 process-guard tests** and
**51 Lean theorem checks**, including all previously established results.
The proofs cover selected editor operations, not the complete native executable.
They include unchanged-file codec round trips, save-conflict rejection, UTF-8,
indentation round trips, navigation bounds, Local-mode gates and bounded buffers.

```sh
python3 leanedit/check_proofs.py
python3 leanedit/build_document.py
```

Desktop GUI validation remains outstanding in the restricted build session:
the GUI suite aborts during native macOS initialization. Run it from a desktop
Terminal against the app you just built; it opens windows and uses the clipboard:

```sh
dist/LeanEdit.app/Contents/MacOS/LeanEdit --gui-self-test
```

Lean, Tcl/Tk, GMP and libuv license notices are included in the application.
Tcl/Tk notices and Tcl headers are also retained in `leanedit/vendor/`.
