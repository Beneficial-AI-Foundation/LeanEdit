# EditorLean

A native text editor with its application logic written in Lean and a small C bridge to Tcl/Tk. The current version is 1.0.4 and targets Apple silicon on macOS 14 or later, x86_64 Linux, and x86_64 Windows (10 1903+ / Server 2022).

## Contents

- `editor_lean/EditorLean.lean`: editor implementation and native/GUI self-tests.
- `editor_lean/bridge.c`: Tcl/Tk and POSIX bridge.
- `editor_lean/EditorLeanProofs.lean`: 21 universal theorems about selected editor operations.
- `editor_lean/vendor/`: Tcl headers and Tcl/Tk license notices.
- [EditorLean.pdf](EditorLean.pdf): user guide, test catalogue, and verification report.
- `EditorLean.tex`: documentation source.
- [editor_lean/README.txt](editor_lean/README.txt): detailed implementation, build, and diagnostic notes.

This repository preserves the original `editor_lean/` layout so the build and documentation scripts can run from the repository root. Generated C, build caches, logs, and packaged applications are excluded from version control.

## Build

Prerequisites are Lean 4.35.0-rc3, Python 3, Apple Command Line Tools, Homebrew GMP and libuv static libraries, and a Tcl/Tk 9.0.4 runtime bundle. The Tcl/Tk runtime is an external dependency and is not included here. Its directory must contain `libtcl9.0.dylib`, `libtcl9tk9.0.dylib`, `_tcl_data`, `_tk_data`, and `tcl9`.

```sh
python3 editor_lean/build.py --tk-bundle /absolute/path/to/TclTk/Frameworks
```

The build defaults to `~/.elan/toolchains/leanprover--lean4---v4.35.0-rc3`; use `--toolchain` to override it. Without `--tk-bundle`, it looks for a previously packaged Python Editor runtime at `dist/Editor.app/Contents/Frameworks`.

The script compiles the application, runs native self-tests, signs the bundle locally, and creates `dist/EditorLean.app` and `dist/EditorLean-AppleSilicon.zip`.

### Linux (x86_64)

Prerequisites are Lean 4.35.0-rc3 (via elan), Python 3, a system C compiler (`cc`), and the X11/Xft/fontconfig development libraries. Tcl/Tk 9.0.4 is not packaged by most distributions, so build it from the official source tarballs into a local prefix:

```sh
# from tcl9.0.4/unix and then tk9.0.4/unix
./configure --prefix=$PWD/../../../tcltk-9.0.4 --enable-shared --disable-zipfs [--enable-xft for Tk]
make && make install
```

The build defaults to the prefix `.editor-lean-build/tcltk-9.0.4`; use `--tk-bundle /path/to/prefix` to override it.

```sh
python3 editor_lean/build.py
```

This compiles the application, runs the native self-tests, and creates a relocatable tree `dist/EditorLean/` (`bin/`, bundled Tcl/Tk in `lib/`, script libraries in `share/editorlean/`, a `.desktop` file, and `diagnose-editorlean.sh`) plus `dist/EditorLean-linux-x86_64.tar.gz`. The app uses the system X11 libraries and runs under XWayland on Wayland desktops. On Linux, shortcuts use Control and the editor font is the fontconfig `Monospace` family.

### Windows (x86_64)

The release build is one offline PowerShell script that starts from pinned files only (Lean 4.35.0-rc3's Windows release, the Tcl/Tk 9.0.4 source archives, an MSYS2 base snapshot with the CLANG64 clang/lld/MinGW-w64 packages, and the CPython embeddable zip; names and SHA-256 are in the script and in `[platform.windows-x86_64]` of `veriapps-build.toml`):

```powershell
# all pinned files in C:\deps; Windows Server 2022 or Windows 10 1903+, nothing else installed
$env:SOURCE_DATE_EPOCH = "<commit time>"
powershell -ExecutionPolicy Bypass -File editor_lean\release_windows.ps1 -Deps C:\deps -Out C:\out
```

It checks every input's hash, builds Tcl/Tk from source with MSYS2 CLANG64 (`editor_lean/build_tcltk_windows.sh`; zlib and libtommath are compiled into `tcl90.dll` instead of shipping the prebuilt DLLs from the Tcl archive), checks the proofs against the committed record, and runs `build.py`. That compiles with Lean's own `leanc` (clang, `x86_64-w64-windows-gnu`, UCRT; the MinGW-w64 headers for `bridge.c` come from the CLANG64 sysroot), runs the native self-tests, and writes `dist/EditorLean/` (`EditorLean.exe`, `tcl90.dll`, `tcl9tk90.dll`, script libraries in `lib\`, `licenses\`) plus a deterministic `EditorLean-windows-x86_64.zip`. Two runs in the same work directory (default `C:\elb`) give the same zip byte for byte.

`build.py` alone works too, given the three locations: `python editor_lean\build.py --toolchain <lean> --tk-bundle <tcltk prefix> --mingw-sysroot <msys64>\clang64`.

On Windows, shortcuts use Control, the editor font is Cascadia Mono or Consolas, shell commands run with `cmd.exe /d /s /c`, saves go through `ReplaceFileW` (or `MoveFileExW` for a new file) after resolving links with `GetFinalPathNameByHandleW`, and Print opens the preview in the default browser. `EditorLean.exe` is a GUI program; started from a console it attaches to it, so `EditorLean.exe --self-test | more` shows the report.

## Verification

```sh
python3 editor_lean/check_proofs.py
dist/EditorLean.app/Contents/MacOS/EditorLean --self-test   # macOS
dist/EditorLean/bin/EditorLean --self-test                   # Linux
dist\EditorLean\EditorLean.exe --self-test | more            # Windows
```

On Linux (Arch, GNOME on Wayland via XWayland), 64 native and 20 GUI self-tests pass. On Windows Server 2022 (x86_64), 64 native and 20 GUI self-tests pass on the release build. The macOS build has not been rebuilt or retested since the Linux port; its code paths are kept behind platform checks but are unverified on a Mac.

The proof checker compiles a fresh application import, checks all 21 theorems, audits their axioms, and regenerates `editor_lean/verification.json` and an ignored verification log. The record omits the host platform, so macOS and Linux runs produce the same file. Set `EDITORLEAN_LEAN` to override the Lean executable.

To rebuild the PDF, install a LaTeX distribution with `latexmk` and run:

```sh
python3 editor_lean/build_document.py
```

The GUI self-test must run in a normal logged-in desktop session and uses temporary editor windows and the clipboard:

```sh
dist/EditorLean.app/Contents/MacOS/EditorLean --gui-self-test
```

The existing release notes report 64 passing native tests. The diagnostic launcher has been confirmed to work; ordinary Finder activation and the full GUI suite remain unverified. The formal proofs cover selected operations, not the entire editor.
