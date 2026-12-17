# LeanEdit

LeanEdit is a native macOS text editor with application logic written in Lean,
compiled to C and then to an Apple silicon executable. Tcl/Tk supplies the
native desktop widgets. The current version is **1.3.0**. The same sources also
build for x86_64 Linux (X11/XWayland) and x86_64 Windows (10 1903+ / Server 2022);
see [Linux and Windows](#linux-and-windows) and [Release builds](#release-builds-verilib).

Repository: [metegmark/LeanEdit](https://github.com/metegmark/LeanEdit).
Read the [user guide and verification report](LeanEdit.pdf), especially
Sections 3.2–3.6 for what is proved and what remains open.

## Download the Mac app

**[LeanEdit 1.3.0 for Mac — Apple silicon](RELEASES/LeanEdit-AppleSilicon.zip)**

Requires macOS 14 or later. Open the ZIP link above and click **Download raw file**
on GitHub. Unzip the download and open `LeanEdit.app`.
Sign into GitHub with access to this private repository to download it.

The app ZIP and checksum are in the **[RELEASES folder](RELEASES/)** shown in
the repository file listing above. This folder is the only place we publish app
packages on GitHub.

## Features

- Multiple document windows, a live Window menu, split panes and explicit activation on editor clicks.
- Search and replacement, rectangular selections, indentation, paragraph filling, macros and undo.
- UTF-8 files with BOM/newline handling, save-conflict checks and atomic replacement. Saving rejects output that would change the text when reopened.
- Local mode, enabled at startup under Preferences: blocks Shell and Print, uses a private clipboard and rejects remote-volume file access.
- Preferences: **Save preference file: ON/OFF**, default ON. Only wrapping, status visibility, font size and the switch are persisted. No automatic document backups or startup logs.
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
| `SRC/LEAN/SPEC/SPECS_FOR_HUMANS/` | Primary guarantees, grouped into Security, Privacy, Stability and Correctness |
| `SRC/LEAN/SPEC/SECONDARY_SPECS/` | Supporting contracts and shared vocabulary, grouped into the same four categories |
| `SRC/LEAN/PROOF/` | Proofs and proof-only lemmas; imports SPEC and CODE |
| `SRC/LEAN/TCL/` | Widget/clipboard policy and its tests; inside the Lake project because CODE includes them with `include_str` |
| `SRC/NATIVE/` | C bridge and vendored Tcl headers/license notices |
| `SRC/BUILD/` | Build, verification and test scripts |
| `SRC/LAUNCH/`, `SRC/ASSETS/` | Launchers and icon source |
| `SRC/DOC/` | Manual source and supplementary documentation |
| `verification.json` | Specification-to-proof inventory and source fingerprints |

Start with [the specification catalogue and its explicit limitations](SRC/LEAN/SPEC/README.md).
The top-level folders are `SPECS_FOR_HUMANS/` (18 primary promises) and
`SECONDARY_SPECS/` (84 supporting statements plus shared vocabulary). Each contains
`Security/`, `Privacy/`, `Stability/` and `Correctness/`. Their
`/--PRIMARY SPEC` and `/--SECONDARY SPEC` markers are enforced by the checker.
The 18 primary guarantees include 15 exact conjunctions of supporting contracts.
All 78 original proposition bodies are preserved. The
[certificate and specification review](SRC/DOC/certificate-spec-comparison.tex)
led to nine additional contracts, including one for the document decoder's
handling of UTF-8 after an optional leading BOM.
The checker enforces the preservation catalogue and CSV/source agreement.
SPEC imports no project proofs;
`verification.json` records each statement's category and kind.
Whole-app network isolation, crash freedom and allocations within available RAM
remain unproved. Local mode and preference persistence are separate controls;
see the catalogue for differences from the proposed Privacy mode policy.

Three Lake libraries enforce the intended separation:

```sh
cd SRC/LEAN
lake build LeanEditCode    # implementation only
lake build LeanEditSpec    # statements, without project proofs
lake build LeanEditProof   # all proof modules and the axiom audit
lake build                 # all three (the default targets, which VeriLib certifies)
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
The prepared 1.3.0 workspace release is in `dist/LeanEdit-1.3.0/`; older apps
remain untouched when process inspection is unavailable.

To override the runtime or toolchain for an app-only build:

```sh
python3 SRC/BUILD/build.py --tk-bundle /path/to/runtime --toolchain /path/to/toolchain --stage-only
```

Set `LEANEDIT_LEAN` to an alternate Lean binary for proof checking.

## Verification

Version 1.3.0 passes **162 native assertions**, **9 process-guard tests** and
**102 specification/proof checks**: 18 primary guarantees and 84 supporting
contracts, including all 78 previously established propositions.
The checker first compiles CODE alone, then SPEC with no proof artifacts, then
checks that every named specification has its matching proof and permitted axioms.
The proofs cover selected editor operations, not the complete native executable.
They include a postcondition of the actual save operation: whenever it succeeds,
reopening the same path with the saved bytes restores the entire saved `Document`
and exactly the supplied text. Filesystem reads/writes must honor their contracts;
cursor position, undo and other window state are not part of that document.
Saves that would lose a literal leading BOM or normalize carriage returns fail
before writing. The earlier byte-preservation and conflict proofs still hold.

Local-mode copy/cut/paste uses one in-memory buffer shared by the process's windows,
including Tcl clipboard and selection routes. Lean proofs establish those Lean
routes and the file-write authorization gates; the C/Tcl wiring is tested, not
formally verified. This is not a whole-program trace proof or a promise about OS
swap, crash reports, native dialogs, cloud sync or other programs.

Preferences live at
`~/Library/Preferences/local.productivity.LeanEdit.preferences`
(Linux: `~/.config/leanedit.preferences`; Windows: `%APPDATA%\LeanEdit.preferences`).
Turning persistence OFF writes OFF once while the previous setting is ON, then
suppresses subsequent preference writes, including after restart. Enabling it
explicitly permits writing again. A failed transition shows an error; the current
session still switches OFF, but that choice may not survive restart. The native
preferences gate requires the fixed filename and a canonical settings record.
Normal Local-mode GUI file writes are restricted to explicit document saves
(including their temporary staging files) and authorized preferences. Shell and
Print remain blocked. Opt-in test/benchmark modes use synthetic temporary files.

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

## Linux and Windows

The Lean code keeps every platform difference behind `System.Platform.isOSX` /
`isWindows` branches (`onMac`, `onWindows`); no specification or proof changes.
The C bridge has POSIX (macOS, Linux) and Win32 implementations of the same
functions. On both platforms shortcuts use Control and menus show `Ctrl+`.

- **Linux** (x86_64, X11; Wayland through XWayland): `dist/LeanEdit/` with
  `bin/LeanEdit`, the bundled Tcl/Tk in `lib/`, script libraries in
  `share/leanedit/`, a `.desktop` file and the icon. The editor font is the first
  installed of Adwaita Mono, DejaVu Sans Mono, Noto Sans Mono, Liberation Mono,
  Ubuntu Mono and Cascadia Mono; clipboard text is read as UTF8_STRING. In Local
  mode, network and FUSE file systems (NFS, SMB/CIFS, AFS, Coda, Ceph, Lustre, 9P,
  NCP, sshfs/rclone/GVfs) count as remote volumes. Print opens the preview with
  `xdg-open`.
- **Windows** (x86_64): `dist/LeanEdit/` with `LeanEdit.exe`, `tcl90.dll`,
  `tcl9tk90.dll`, script libraries in `lib\` and `licenses\`. The editor font is
  Cascadia Mono or Consolas; shell commands run with `cmd.exe /d /s /c`; Cancel ends
  the whole process tree. Files are read through handles (regular disk files only;
  UNC paths and network drives are remote volumes in Local mode); saves resolve
  links with `GetFinalPathNameByHandleW` and replace the file with `ReplaceFileW`
  (keeping its attributes and ACL) or `MoveFileExW` for a new file. Print opens the
  preview in the default browser. `LeanEdit.exe` is a GUI program; started from a
  console it attaches to it, so `LeanEdit.exe --self-test | more` shows the report.

Each package carries a short `README.txt` for its own system, from
`SRC/DOC/README-linux.txt` and `SRC/DOC/README-windows.txt`; the full release
notes stay in `SRC/DOC/README.txt`.

To build by hand, give `SRC/BUILD/build.py` a Lean 4.35.0-rc3 toolchain and a
Tcl/Tk 9.0.4 install prefix built from the official sources (Linux:
`./configure --prefix=... --disable-zipfs` in `tcl9.0.4/unix`, then `--enable-xft`
in `tk9.0.4/unix`):

```sh
python3 SRC/BUILD/build.py --toolchain ~/.elan/toolchains/leanprover--lean4---v4.35.0-rc3 --tk-bundle /path/to/tcltk   # Linux
python SRC\BUILD\build.py --toolchain C:\lean --tk-bundle C:\tcltk --mingw-sysroot C:\msys64\clang64             # Windows
```

## Release builds (VeriLib)

Every downloadable package is built by VeriLib from the tagged commit, not taken
from `RELEASES/`. `veriapps-build.toml` is the recipe: it names every third-party
input by version and SHA-256 (never by URL), and VeriLib builds each platform twice
offline and publishes only when both runs give identical bytes. Each build first
runs `SRC/BUILD/check_proofs.py` and requires the regenerated `verification.json`
to equal the committed one byte for byte (the record omits the host platform, so
macOS, Linux and Windows produce the same file), then runs the native self-tests.

| Platform | Steps | Output |
| --- | --- | --- |
| Linux x86_64 | `[build]` in a pinned Debian 12 container: Tcl/Tk 9.0.4 from source, proof check, `build.py`, deterministic tar | `LeanEdit-linux-x86_64.tar.gz` |
| macOS arm64 | `bash SRC/BUILD/release_macos.sh /deps /out`: Tcl/Tk 9.0.4 (Aqua), GMP 6.3.0 and libuv 1.53.0 for macOS 14 from source with the Xcode Command Line Tools only (no Homebrew, no network), proof check, `build.py --tcltk-prefix --compat-libs`, ad-hoc signature, deterministic ZIP (`pack_zip.py`) | `LeanEdit-macos-arm64.zip` |
| Windows x86_64 | `SRC\BUILD\release_windows.ps1`: pinned MSYS2 CLANG64 toolchain, Tcl/Tk 9.0.4 from source (`build_tcltk_windows.sh`), proof check, `build.py` with Lean's own `leanc`, no PE timestamps, deterministic zip | `LeanEdit-windows-x86_64.zip` |

The release build makes the macOS icon without Pillow (the 1024 x 1024 artwork as
the ICNS `ic10` entry). `.github/workflows/verilib-release.yml` asks VeriLib for a
release when a `v*` tag is pushed. VeriLib certifies the Lake project in `SRC/LEAN`.
The `Dockerfile` is a minimal self-service Linux build from sources you supply.

Lean, Tcl/Tk, GMP and libuv license notices are included in the application.
Tcl/Tk notices and Tcl headers are also retained in `SRC/NATIVE/vendor/`.
