# LeanEdit

LeanEdit is a native macOS text editor with application logic written in Lean,
compiled to C and then to an Apple silicon executable. Tcl/Tk supplies the
native desktop widgets. The current version is **1.2.2**.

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

## Source layout and dependency layers

All project source lives under `SRC/`. Lean files are confined to the three
subdirectories of `SRC/LEAN/` below. Root build commands and manual sources are
convenience symlinks; their real files are in `SRC/BUILD/` and `SRC/DOC/`.
Generated files, external runtime dependencies and preserved history are separate.

| Path | Contents and allowed dependencies |
| --- | --- |
| `SRC/LEAN/CODE/` | Implementation; imports neither SPEC nor PROOF |
| `SRC/LEAN/SPEC/` | 51 named propositions and specification helpers; imports CODE |
| `SRC/LEAN/PROOF/` | Proofs and proof-only lemmas; imports SPEC and CODE |
| `SRC/NATIVE/` | C bridge and vendored Tcl headers/license notices |
| `SRC/TCL/` | Widget/clipboard policy and its tests |
| `SRC/BUILD/` | Build, verification and test scripts |
| `SRC/LAUNCH/`, `SRC/ASSETS/` | Launchers and icon source |
| `SRC/DOC/` | Manual source and supplementary documentation |
| `verification.json` | Specification-to-proof inventory and source fingerprints |

Start with [the ordered specification catalogue](SRC/LEAN/SPEC/README.md).
Every specification has a brief English description. Groups lead with file
recovery and save safety, then privacy, resources, encoding, editing and navigation.
Broader unproved goals remain in manual Section 3.2 rather than being presented
as proved specifications.

Three Lake libraries enforce the intended separation:

```sh
cd SRC/LEAN
lake build LeanEditCode    # default target: implementation only
lake build LeanEditSpec    # statements, without project proofs
lake build LeanEditProof   # all proof modules and the axiom audit
```

The native app builder compiles only `CODE/LeanEdit.lean` and the C bridge. It
never links SPEC or PROOF. Proofs intrinsic to implementation data types (such
as the bounded buffer invariant) stay with those types and are erased by Lean.
No binary-size reduction is claimed: the earlier builder also excluded the
separate proof file.

Generated apps belong in `dist/`; build state and generated C in
`.leanedit-build/`; temporary files in `tmp/`. These are excluded from Git,
as are Lake build artifacts, private conversation records and historical archives.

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
The prepared 1.2.2 workspace release is in `dist/LeanEdit-1.2.2/`; older apps
remain untouched when process inspection is unavailable.

To override the runtime or toolchain for an app-only build:

```sh
python3 SRC/BUILD/build.py --tk-bundle /path/to/runtime --toolchain /path/to/toolchain --stage-only
```

Set `LEANEDIT_LEAN` to an alternate Lean binary for proof checking.

## Verification

Version 1.2.2 passes **108 native assertions**, **9 process-guard tests** and
**51 specification/proof checks**, including all previously established results.
The checker first compiles CODE alone, then SPEC with no proof artifacts, then
checks that every named specification has its matching proof and permitted axioms.
The proofs cover selected editor operations, not the complete native executable.
They include unchanged-file codec round trips, save-conflict rejection, UTF-8,
indentation round trips, navigation bounds, Local-mode gates and bounded buffers.

```sh
python3 SRC/BUILD/check_proofs.py
python3 SRC/BUILD/build_document.py
```

Desktop GUI validation remains outstanding in the restricted build session:
the GUI suite aborts during native macOS initialization. Run it from a desktop
Terminal against the app you just built; it opens windows and uses the clipboard:

```sh
dist/LeanEdit.app/Contents/MacOS/LeanEdit --gui-self-test
```

Lean, Tcl/Tk, GMP and libuv license notices are included in the application.
Tcl/Tk notices and Tcl headers are also retained in `SRC/NATIVE/vendor/`.
