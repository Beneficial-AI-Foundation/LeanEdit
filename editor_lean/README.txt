EditorLean 1.0.4 — the NEdit-style editor rewritten in Lean
======================================================

Open ../dist/EditorLean.app. The ZIP is ../dist/EditorLean-AppleSilicon.zip.
This build is for Apple silicon and macOS 14 or later; see LINUX PORT below
for the x86_64 Linux build. Python, Lean, Homebrew,
and an internet connection are not required to RUN the packaged app.
The original editor.py and Editor.app have been retained separately.

IMPLEMENTATION

EditorLean.lean contains the document model, file-change checks, editing and
search commands, menus and keyboard bindings, split panes, bookmarks, ctags,
macros, asynchronous shell jobs, and tests. Lean generates generated/EditorLean.c;
leanc compiles that C and links it into the native executable.

bridge.c is a small handwritten bridge for Tcl/Tk widgets, callbacks, Unicode
character classification and atomic POSIX file replacement. The interface still
uses Tcl/Tk, as the original editor did. This is a Lean rewrite of the editor
logic, not a Python launcher. Lean code is type-checked; this is not a formally
proved editor.

FINDER STARTUP CHANGE IN 1.0.4

Finder normally starts applications with stdin attached to /dev/null. The
previous embedding left Tcl's startup-script field empty, so macOS Tk took
its interactive Wish-console startup path, creating a second interpreter.
Terminal launch did not take that path. The native entry now registers the
bundled native-startup.tcl marker, sets tcl_interactive=0 and initializes the
Tcl argv variables before loading Tk. The marker is not executed by our native
main. TK_CONSOLE is cleared so inherited shell settings cannot force a console.

Native tests verify the startup configuration with a minimal environment and
stdin=/dev/null. Finder activation itself still requires desktop confirmation.
Save work and quit all running EditorLean windows before trying the rebuilt app
in Finder, so macOS does not reactivate an older running executable.

Finder-style launches now record startup stages in EditorLean-Finder-startup.log
beside the app, if that folder is writable. The stream is kept separately from
stdout/stderr because Tk can redirect those to /dev/null. This permits diagnosis
without launching from Terminal. Startup command arguments and document contents
are not traced. The diagnostic .command launcher remains available.

TYPING FIX IN 1.0.3

The generic keyboard binding previously substituted Tk's %A value directly into
an expression. Ordinary letters were then parsed as bare Tcl expression tokens,
causing an Application Error popup. The binding now passes the character and
modifier state as arguments to a procedure, whose expression uses variables.
Regression tests run that exact procedure through the bundled Tcl interpreter
for ordinary text, whitespace, quotes, brackets, Unicode, shortcut modifiers,
and command-like strings. Real key-event checks were also added to the GUI suite.

Quit any older running EditorLean instance, saving work first, and relaunch
using ../dist/Diagnose EditorLean.command. The user confirmed that this launch
path opens the editor. Normal Finder activation is still not confirmed working.

DESKTOP DIAGNOSTICS IN 1.0.2

The user still reports a macOS "not responding" popup after the 1.0.1 thread
fix. The remaining cause is not confirmed. Do not treat the native test suite
as proof that Finder launches the app successfully.

From Finder, double-click ../dist/Diagnose EditorLean.command. This starts the
exact bundled executable directly, opens a Terminal window, and captures its
startup stages and errors in ../dist/EditorLean-startup.log. It does not stop
any existing editor instance. Close a working editor normally to end the
launcher. The diagnostics are disabled for ordinary launches; only startup
command names, not document contents or command arguments, are traced.

STARTUP FIX IN 1.0.1

Lean 4.35's generated launcher normally invokes the application on a worker
thread with a large stack. macOS AppKit/Tk requires the OS main thread. A C
startup constructor now sets Lean's supported LEAN_MAIN_USE_THREAD=0 switch
before the generated main runs, including when launched from Finder. The GUI
bridge also rejects initialization on a worker thread with a clear error.
This fixes a real startup defect in 1.0; the original worker-thread crash was
incorrectly attributed solely to the restricted build session.

Files must be UTF-8. Saves retain the original BOM and newline style, preserve
unchanged file bytes, and prompt before overwriting a changed/deleted file or an
existing Save As destination. Files are staged beside the destination before
atomic replacement. The app checks open files for external changes periodically.
Print opens a local HTML preview in your browser, where Command-P prints it.

BUILD ON macOS (from the parent project directory)

  python3 editor_lean/build.py

Build prerequisites: Lean 4.35.0-rc3, Apple Command Line Tools, Homebrew GMP and
libuv static libraries, and Tcl/Tk 9.0.4. The build defaults to the already
installed ~/.elan/toolchains/leanprover--lean4---v4.35.0-rc3 and reuses Tcl/Tk
from dist/Editor.app/Contents/Frameworks. --toolchain and --tk-bundle override
those two locations. The Tcl bundle must contain libtcl9.0.dylib,
libtcl9tk9.0.dylib, _tcl_data, _tk_data and tcl9. Public Tcl 9.0.4 headers and
licenses are included in vendor/. No network downloads occur during the build.

The essential compilation steps are:

  lean -c editor_lean/generated/EditorLean.c editor_lean/EditorLean.lean
  leanc -O2 ... editor_lean/generated/EditorLean.c editor_lean/bridge.c ...

build.py supplies the include/library paths and SDK flags, packages the Tcl/Tk
runtime, runs native tests, signs the bundle locally and creates the ZIP.
It sets LEAN_CC=/usr/bin/clang because the bundled Lean compiler's default
header search excludes the macOS SDK headers needed by the GUI bridge.
The Lean runtime is statically linked. Static Homebrew GMP/libuv are used for
macOS 14 compatibility instead of the copies targeting macOS 15 in this Lean
installation. The finished executable dynamically loads only bundled Tcl/Tk
and Apple system libraries. Third-party license texts are in the app Resources.

RELEASE BUILD ON macOS (from pinned sources)

  bash editor_lean/release_macos.sh DEPS OUT

This is the reproducible release recipe ([platform.macos-arm64] in
veriapps-build.toml). DEPS holds the pinned archives tcl9.0.4-src.tar.gz,
tk9.0.4-src.tar.gz, gmp-6.3.0.tar.xz and libuv-v1.53.0-dist.tar.gz (directly
or as DEPS/<name>/<file>); their sha256 are checked. It uses only the Xcode
Command Line Tools and the Lean toolchain ($LEAN_TOOLCHAIN), offline. Tcl/Tk
9.0.4 are built as Aqua dylibs with @rpath install names, GMP and libuv as
static libraries, all for macOS 14. After the proof check it runs

  python3 editor_lean/build.py --tcltk-prefix PREFIX --compat-libs DIR

(--tcltk-prefix replaces --tk-bundle; --compat-libs holds libgmp.a, libuv.a and
licenses/ and replaces Homebrew), then packs OUT/EditorLean-macos-arm64.zip with
editor_lean/pack_zip.py: sorted entries, every time SOURCE_DATE_EPOCH, no
extended attributes. Build paths are mapped out of the binaries and no debug
map is linked, so two runs give the same ZIP byte for byte. The icon came from
the --tk-bundle runtime (icon-windowed.icns), so this build shows the generic
application icon.

TESTS

  dist/EditorLean.app/Contents/MacOS/EditorLean --self-test
  dist/EditorLean.app/Contents/MacOS/EditorLean --gui-self-test

64 native tests passed on macOS 14.6.1, covering main-thread startup and rejection
of worker-thread GUI initialization, the C/Lean callback boundary,
Unicode and NUL data, Tcl quoting, document encoding, atomic saves, conflicts,
symlinks, permissions, and asynchronous shell I/O and cancellation.

The GUI suite exercises real widgets, search/replacement, undo, clipboard,
shared split panes, rectangular editing, macros and shell filtering. Run it
from Terminal in a normal logged-in desktop session; it opens temporary editor
windows and uses the clipboard. It can also be requested with build.py --gui-test.
GUI validation still cannot complete in the restricted build session: launching
through macOS Launch Services returns kLSServerCommunicationErr (-10822), and
direct GUI initialization aborts in macOS application registration even on the
main thread. The corrected thread placement is verified independently by the
native tests. The user confirmed direct desktop launch through the diagnostic
launcher; normal Finder activation and the full GUI test suite remain unverified.

LINUX PORT

The same sources also build for x86_64 Linux. Nothing is forked: the Lean code
selects platform behavior with System.Platform.isOSX, bridge.c guards its
macOS-only calls with __APPLE__, and build.py chooses its packaging path from
sys.platform. On Linux:

- Shortcuts are Control-only and menus show Ctrl+ labels. Tk's Command modifier
  on X11 is an unrelated modifier bit, so Command aliases are bound only on macOS.
- The editor font is the first installed of Adwaita Mono, DejaVu Sans Mono,
  Noto Sans Mono, Liberation Mono, Ubuntu Mono, Cascadia Mono, else Monospace.
  Tk does not follow fontconfig's alias preferences, so plain "Monospace" can
  resolve to a Courier clone.
- Clipboard and PRIMARY reads request UTF8_STRING first. X11 Tk otherwise uses
  the Latin-1 STRING target and garbles non-ASCII text from GTK/Qt/Wayland apps.
- Print preview opens with xdg-open, detached from the editor.
- The ::tk::mac Quit/OpenDocument hooks are installed only on macOS; on Linux
  files are opened from the command line (the .desktop file passes %F).
- The bridge finds its main thread by gettid() == getpid(), its executable
  through /proc/self/exe, and its Tcl/Tk scripts in bin/../share/editorlean.

Tk 9.0.4 has no Wayland backend. On Wayland desktops the editor runs through
XWayland and needs the system libX11, libXft and fontconfig libraries. Under
fractional display scaling XWayland windows may render blurred.

BUILD ON LINUX (from the parent project directory)

Most distributions ship only Tcl/Tk 8.6, so build Tcl 9.0.4 and Tk 9.0.4 from
the official source tarballs into a local prefix, by default
.editor-lean-build/tcltk-9.0.4:

  (tcl9.0.4/unix) ./configure --prefix=PREFIX --enable-shared --disable-zipfs
  (tk9.0.4/unix)  ./configure --prefix=PREFIX --enable-shared --disable-zipfs \
                      --with-tcl=PREFIX/lib --enable-xft
  make && make install   (in each)

--disable-zipfs keeps the script libraries as plain directories that build.py
can bundle. Then:

  python3 editor_lean/build.py [--tk-bundle PREFIX]

build.py compiles with the toolchain's leanc using the system C compiler
(LEAN_CC=cc), since the toolchain's clang has no C library headers on Linux.
The Lean runtime, GMP and libuv are linked statically from the toolchain.
The result is a relocatable tree dist/EditorLean/ (bin/, bundled Tcl/Tk in lib/
with runpath $ORIGIN/../lib, scripts in share/editorlean/, a .desktop file,
licenses and diagnose-editorlean.sh) and dist/EditorLean-linux-x86_64.tar.gz.
The diagnostic launcher logs startup stages to
${XDG_STATE_HOME:-~/.local/state}/editorlean/EditorLean-startup.log.

Linux tests:

  dist/EditorLean/bin/EditorLean --self-test
  dist/EditorLean/bin/EditorLean --gui-self-test

On Arch Linux with GNOME on Wayland (XWayland), 64 native tests and 20 GUI
tests passed, including a GUI check that the chosen monospace family is applied.
The macOS build has not been rebuilt or retested since the Linux port; its
code paths are kept behind platform checks but remain unverified on a Mac.

The proof record verification.json omits the host platform, so running
check_proofs.py on either system yields the same record for the same sources.

SOURCE REFERENCES

Lean C backend / FFI:
https://lean-lang.org/doc/reference/latest/Run-Time-Code/Foreign-Function-Interface/
https://lean-lang.org/doc/reference/latest/Elaboration-and-Compilation/
Lean main-thread switch (runtime/thread.cpp, run_with_thread_stack):
https://github.com/leanprover/lean4/blob/v4.35.0-rc3/src/runtime/thread.cpp
Tcl headers: https://github.com/tcltk/tcl/tree/core-9-0-4/generic
Tk runtime: https://github.com/tcltk/tk/tree/core-9-0-4
