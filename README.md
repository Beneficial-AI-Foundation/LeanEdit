# LeanEdit

LeanEdit is a native macOS text editor with application logic written in Lean,
compiled to C and then to an Apple silicon executable. Tcl/Tk supplies the
native desktop widgets. The current version is **1.4.3** (`appRelease` in `SRC/LEAN/CODE/LeanEdit.lean`;
earlier releases were numbered 1.0.x and 1.3.0, and 0.7 was a development number). The same sources also build for x86_64
Linux and x86_64 Windows; see [Linux](#linux), [Windows](#windows) and
[Release builds](#release-builds-verilib).

Repository: [metegmark/LeanEdit](https://github.com/metegmark/LeanEdit).
Read the [user guide and verification report](LeanEdit.pdf), especially
Sections 3.2–3.6 for what is proved and what remains open.

## Download

Signed app downloads, with their checksums and certificate, are on the store page,
[veriapps.org/apps/leanedit](https://veriapps.org/apps/leanedit). Requires macOS 14
or later on Apple silicon. Unzip the download and move `LeanEdit.app` to Applications.
This repository holds only what is needed to build and verify LeanEdit.

## Features

- Multiple document windows, a live Window menu, split panes and explicit activation on editor clicks.
- Search and replacement, rectangular selections, indentation, paragraph filling, macros and undo.
- UTF-8 files with BOM/newline handling, save-conflict checks and normally atomic replacement. Saving rejects output that would change the text when reopened.
- Local mode, enabled at startup under Preferences: blocks Shell and Print, uses a private clipboard and rejects remote-volume file access.
- Preferences: **Save preference file: ON/OFF**, default ON. Only wrapping, status visibility, font size and the switch are persisted. No automatic document backups or startup logs.
- Admission limits: 16 MiB files, 8 MiB editable UTF-8 text, four windows, two panes per window, 10,000 matches for Replace All, bounded undo, macros and shell output.

Local mode is an application policy. Other programs and cloud-sync services
remain outside it. Resource limits reject oversized requests but do not reserve
RAM or establish whole-application crash freedom.

### Saving on Linux and macOS

LeanEdit normally writes a temporary file beside the original and renames it
into place. If a file has other hard links, or its folder allows writing the
file but prevents replacement, LeanEdit updates the existing file in place.
This preserves the links, but a crash or power loss can interrupt the write.

Before an in-place save, LeanEdit keeps the original bytes in memory. If the
write fails, it tries to restore them. The error tells you whether the file
was unchanged, restored, or may be damaged. If it may be damaged, keep the
window open and use **Save As** to save your edits to another location.

## Source layout and dependency layers

All project source lives under `SRC/`. Lean files are confined to the three
subdirectories of `SRC/LEAN/` below. The root holds only configuration
(`lean-toolchain`, `veriapps-build.toml`), generated files (`specs.csv`,
`verification.json`, `LeanEdit.pdf`, `RELEASES/`), `LICENSE`, this README and
`vendor/`, where a local build looks for the Tcl/Tk runtime (not in Git).
`lean-toolchain` is also in `SRC/LEAN/`, beside the Lake project; `check_proofs.py`
requires the two to be identical.

| Path | Contents and allowed dependencies |
| --- | --- |
| `SRC/LEAN/CODE/` | Implementation; imports neither SPEC nor PROOF |
| `SRC/LEAN/SPEC/SPECS_FOR_HUMANS/` | Primary guarantees, grouped into Privacy & Security, Stability and Correctness |
| `SRC/LEAN/SPEC/SECONDARY_SPECS/` | Supporting contracts and shared vocabulary, grouped into the same three categories |
| `SRC/LEAN/PROOF/` | Proofs and proof-only lemmas; imports SPEC and CODE |
| `SRC/LEAN/TCL/` | Widget/clipboard policy and its tests; inside the Lake project because CODE includes them with `include_str` |
| `SRC/NATIVE/` | C bridge and vendored Tcl headers/license notices |
| `SRC/BUILD/` | Build, verification and test scripts |
| `SRC/TOOLS/` | `specs_csv.py`, which generates `specs.csv` from the primary specifications |
| `SRC/LAUNCH/`, `SRC/ASSETS/` | Launchers and icon source |
| `SRC/DOC/` | Manual source and supplementary documentation |
| `verification.json` | Specification-to-proof inventory and source fingerprints |

Start with [the specification catalogue and its explicit limitations](SRC/LEAN/SPEC/README.md).
The top-level folders are `SPECS_FOR_HUMANS/` (19 primary promises) and
`SECONDARY_SPECS/` (84 supporting statements plus shared vocabulary). Each contains
`Privacy & Security/`, `Stability/` and `Correctness/`. Their
`/--PRIMARY SPEC` and `/--SECONDARY SPEC` markers are enforced by the checker.
The 19 primary guarantees include 15 exact conjunctions of supporting contracts.
All 78 original proposition bodies are preserved. One of them,
`invalid_utf8_rejected`, was strengthened on 16 December 2026 to cover the app's own
decoder; its earlier statement about the Lean library function is kept as
`library_invalid_utf8_rejected` (recorded in `SRC/LEAN/SPEC/catalogue.json`). The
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
python3 SRC/BUILD/rebuild.py
```

This runs process-guard tests, compiles Lean and C, runs native tests, signs and
verifies the app, creates the ZIP, checks every theorem and its axiom dependencies,
and compiles the manual. If a local `answers.tex` exists, it also rebuilds that
private conversation PDF. Temporary files stay in the workspace.

Save work and quit the target app before replacing it. The build refuses to
replace a running app or treat unavailable process inspection as proof it stopped.
To create a separate app without replacing an existing one:

```sh
python3 SRC/BUILD/rebuild.py --stage-only
```

The new release path is recorded in `.leanedit-build/last-staged-release.txt`.
The normal output is `dist/LeanEdit.app`, with `Open LeanEdit.command`,
`Diagnose LeanEdit.command` and `LeanEdit-AppleSilicon.zip` beside it.
Older apps in `dist/` remain untouched when process inspection is unavailable.

To override the runtime or toolchain for an app-only build:

```sh
python3 SRC/BUILD/build.py --tk-bundle /path/to/runtime --toolchain /path/to/toolchain --stage-only
```

Set `LEANEDIT_LEAN` to an alternate Lean binary for proof checking.

## Verification

Version 1.4.3 passes **175 native assertions** and **75 GUI tests** (on Windows 3 more GUI checks of the keyboard focus after dialogs), **9 process-guard tests** and
**103 specification/proof checks**: 19 primary guarantees and 84 supporting
contracts, including all 78 previously established propositions (one of them also
in a stronger form, see above). A certificate that counts every Lean theorem shows more than 103: the proof files also
contain 10 helper lemmas (113 theorems in all at this commit).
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
(Linux: `~/.config/leanedit.preferences`; Windows: `%USERPROFILE%\.config\leanedit.preferences`,
or below `HOME` when that variable is set).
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
python3 SRC/TOOLS/specs_csv.py --check
python3 SRC/BUILD/build_document.py
```

Desktop GUI validation remains outstanding in the restricted build session:
the GUI suite aborts during native macOS initialization. Run it from a desktop
Terminal against the app you just built; it opens windows and uses the clipboard:

```sh
dist/LeanEdit.app/Contents/MacOS/LeanEdit --gui-self-test
```

## Linux

The same sources build for x86_64 Linux (X11; Wayland through XWayland). The Lean
code keeps the platform differences behind `onMac` (`System.Platform.isOSX`); no
specification or proof changes. On Linux shortcuts use Control only and menus show
`Ctrl`, the editor font is the first installed of Adwaita Mono, DejaVu Sans Mono,
Noto Sans Mono, Liberation Mono, Ubuntu Mono and Cascadia Mono, clipboard text is
read as UTF8_STRING, Cancel stops the shell command's whole process group, and Print
opens the preview with `xdg-open`. In Local mode, network and FUSE file systems
(NFS, SMB/CIFS, AFS, Coda, Ceph, Lustre, 9P, NCP, sshfs/rclone/GVfs) count as remote.

`build.py` makes `dist/LeanEdit/` (`bin/LeanEdit`, the bundled Tcl/Tk in `lib/`,
script libraries in `share/leanedit/`, a `.desktop` file and the icon) from a Lean
4.35.0-rc3 toolchain and a Tcl/Tk 9.0.4 prefix built from the official sources
(`./configure --prefix=... --disable-zipfs` in `tcl9.0.4/unix`, then also
`--enable-xft` in `tk9.0.4/unix`):

```sh
python3 SRC/BUILD/build.py --toolchain ~/.elan/toolchains/leanprover--lean4---v4.35.0-rc3 --tk-bundle /path/to/tcltk
```

The VeriApps release build for Linux is the `[build]` section of `veriapps-build.toml`.

## Windows

The same sources build for x86_64 Windows (10 version 1903 or later, Server 2022).
`SRC/NATIVE/bridge.c` has Win32 versions of the file, process and main-thread functions;
no specification or proof changes. The result is `dist/LeanEdit/`: `LeanEdit.exe`,
`tcl90.dll`, `tcl9tk90.dll`, script libraries in `lib\` and `licenses\`.

- Shortcuts use Control; the editor font is Cascadia Mono, Consolas or Lucida Console.
- Files are read through handles: regular disk files only, and UNC paths and network
  drives count as remote in Local mode. A save resolves links, writes a temporary file
  beside the target and swaps it in with `ReplaceFileW` (which keeps attributes and the
  ACL), or `MoveFileExW` for a new file.
- The Lean code starts programs by their POSIX names. On Windows `editor_process_spawn`
  in `bridge.c` runs `/bin/sh -c COMMAND` as `cmd.exe /d /s /c "COMMAND"` and `xdg-open`
  as `explorer.exe`, which opens the print preview in the default browser. Cancel ends
  the command's whole process tree. Shell commands are therefore `cmd.exe` commands, and
  their output must be UTF-8, as on the other systems: use `chcp 65001 >nul & ...` for a
  command that writes non-ASCII text in the console code page.
- `LeanEdit.exe` is a GUI program. Started from a console it attaches to it, so
  `LeanEdit.exe --self-test | more` shows the test report.
- The program is not Authenticode-signed. Its icon is `SRC/ASSETS/LeanEdit.ico` (16 to
  256 px, made from the same `4-graphite.png` artwork): `SRC/NATIVE/LeanEdit.rc` links it
  into `LeanEdit.exe` (Explorer, Start menu, shortcuts), and `build_tcltk_windows.sh` puts
  it in place of Tk's `tk.ico`, which Tk uses for every window (title bar, taskbar).

The VeriApps release build is `[platform.windows-x86_64]` in `veriapps-build.toml`; it runs
`SRC/BUILD/release_windows.ps1`, which builds everything from pinned sources.

## Release builds (VeriLib)

Every downloadable package is built by VeriLib from the tagged commit, not taken
from this repository. `veriapps-build.toml` is the recipe: it names every third-party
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
