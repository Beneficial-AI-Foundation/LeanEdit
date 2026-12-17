LeanEdit 1.3.0 — stronger save and privacy guarantees (27 NOVEMBER 2026)

SPECIFICATION CATALOGUE (30 NOVEMBER 2026)
SRC/LEAN/SPEC has SPECS_FOR_HUMANS and SECONDARY_SPECS folders, each with
Security, Privacy, Stability and Correctness. The human catalogue is consolidated from 43
to 18 guarantees: 14 exact conjunctions and four distinct original promises.
The 39 merged components are now internal contracts; all 78 original proposition
bodies and proofs remain unchanged. There are 92 audited proofs in total: 18 primary
and 74 secondary, plus four vocabulary definitions outside the proof count.
The checker enforces original fingerprints, exact merge coverage, category markers
and CSV/source agreement. See SRC/LEAN/SPEC/README.md and catalogue.json.
Network isolation, whole-app crash freedom and allocations within available RAM
remain unproved. Local mode and preference persistence are separate controls.

Open dist/LeanEdit-1.3.0/LeanEdit.app. The manual has full scope and assumptions.
162 native assertions, 9 build-guard tests and 92 specification/proof checks pass.
Successful Save now rejects lossy encoding before writing. If the saved bytes
remain unchanged and OS reads succeed faithfully, reopening restores the complete
saved Document and exactly the text supplied to Save (not cursor/undo state).
Local clipboard and Tk selection routes use private app memory.
Preferences > Save preference file: ON/OFF defaults ON; only this switch, wrap,
status visibility and font size are saved. OFF is remembered once using the old
ON authorization, then subsequent writes stop until re-enabled.
File: ~/Library/Preferences/local.productivity.LeanEdit.preferences
The native preference writer checks this exact path and canonical settings bytes.
There are no automatic startup logs or document backups. The diagnostic launcher
shows messages only in Terminal. Atomic saves use temporary files beside the target.
These are component proofs; C/Tcl/macOS behavior, paging, crash reports, other
programs and cloud sync are not verified. Desktop GUI validation is outstanding.
The print preview wraps long lines without spaces, keeps a leading blank line and
shows NUL as ␀ (HTML cannot carry U+0000); four native assertions check this page.
When the file changes on disk, the Reload question waits until you stop typing,
and No is its default button. Save asks before overwriting a changed file,
naming it and offering Overwrite, Save As… and Cancel. The status bar shows
the line breaks (LF, CRLF or CR). Shell and Print are greyed out in Local mode.
Keyboard Shortcuts uses the menus' names; About adds the license and links.

LINUX AND WINDOWS
The same 1.3.0 sources build for x86_64 Linux (X11/XWayland) and x86_64 Windows.
There, shortcuts use Control, the editor uses an installed monospace font, and
Print opens the preview in the default browser. Preferences are stored in
~/.config/leanedit.preferences (Linux) or %APPDATA%\LeanEdit.preferences (Windows).
In Local mode, network and FUSE file systems (Linux) and UNC paths and network
drives (Windows) are remote volumes. Windows shell commands run with cmd.exe.
Run the self-tests with: bin/LeanEdit --self-test (Linux) or
LeanEdit.exe --self-test | more (Windows).

HISTORICAL RELEASE NOTES (behaviors below may be superseded by 1.3.0)

LeanEdit 1.2.2 — the NEdit-style editor rewritten in Lean
======================================================

Open dist/LeanEdit-1.2.2/LeanEdit.app and use its adjacent ZIP and launchers.
The default dist/LeanEdit.app remains the previous release in this session.
This build is for Apple silicon and macOS 14 or later. Python, Lean, Homebrew,
and an internet connection are not required to RUN the packaged app.
Historical records and unrelated LeanCalc artifacts are retained in ../archive/.

CHANGES IN 1.2.2 (27 NOVEMBER 2026)

All source files are under SRC/. Lean implementation, statements and proofs
are in SRC/LEAN/CODE, SPEC and PROOF, with separate Lake libraries.
Every one of the 51 specifications has an English description and a proof.

CHANGES IN 1.2.1 (27 NOVEMBER 2026)

The canonical source folder is SRC/ and build state is .leanedit-build/.
Repository: https://github.com/metegmark/LeanEdit

CHANGES IN 1.2.0 (25 NOVEMBER 2026)

Preferences > Local mode is on at each startup. Shell and Print are blocked;
copy/paste uses a private clipboard. File contents must be on a local volume.
Other applications and cloud-sync services are outside this policy. Once exports
have run, restart to return to Local mode; exported data cannot be recalled.

Files are capped at 16 MiB, editable text at 8 MiB, documents at 4 and panes at 2.
Undo payload is capped at 8 MiB (8 steps / 256 mutations); macros at 256 events /
256 KiB; each shell output stream at 1 MiB. Oversized reads and edits return errors.
These limits do not reserve RAM and do not prove all allocations or app paths safe.
108 native tests and 51 universal theorem checks pass. New proof scope and limits
are in LeanEdit.pdf. The GUI suite still aborts at native initialization here.

HISTORICAL CHANGES IN 1.1.0 (25 NOVEMBER 2026)

Adopted the LeanEdit name, including bundle, executable, launchers, source
modules and manual. Body clicks explicitly activate/raise windows before custom
text bindings stop propagation. Window lists all live documents and restores
minimized selections. Modal grabs are respected. Desktop GUI regressions were
added but cannot run in this restricted session (native initialization aborts).

Zero indentation now preserves leading tabs. Positive indent/unindent round trips,
word-navigation bounds and directions, and unchanged decoded-file codec round
trips are proved. All 33 public theorems use only standard logical axioms.
72 native tests and 9 build-guard tests pass. At that release no application-level size cap existed;
1/4/16 MiB headless file checks passed, without a GUI latency guarantee.
Shell commands may send data over a network, so the app is not a privacy sandbox.

IMPLEMENTATION

LeanEdit.lean contains the document model, file-change checks, editing and
search commands, menus and keyboard bindings, split panes, bookmarks, ctags,
macros, asynchronous shell jobs, and tests. Lean generates .leanedit-build/native/LeanEdit.c;
leanc compiles that C and links it into the native executable.

bridge.c is a small handwritten bridge for Tcl/Tk widgets, callbacks, Unicode
character classification and atomic POSIX file replacement. The interface still
uses Tcl/Tk, as the original editor did. This is a Lean rewrite of the editor
logic, not a Python launcher. Lean code is type-checked; this is not a formally
proved editor.

FINDER STARTUP DIAGNOSIS - 17 NOVEMBER 2026

The user's supplied Claude investigation identifies a stale 1.0 process, not
another 1.0.4 startup-code defect. PID 96924 had started before the rebuild;
its sampled version was 1.0 (1), and its worker was stuck initializing Tk off
macOS's main thread. LaunchServices kept activating that windowless process.
The report says that after terminating it, the on-disk 1.0.4 build registered
as build 5, reached the GUI event loop, and remained running through open.
The investigator did not visually inspect a window; one short-lived test
was not explained conclusively. These are supplied observations, not a new
successful desktop test by Codex.

The real code correction was 1.0.1's LEAN_MAIN_USE_THREAD=0. The startup-script,
Wish-console, tcl_interactive, TK_CONSOLE and logging changes in 1.0.2-1.0.4
remain in place, but are not credited as the fix for stale-instance routing.
The diagnostic launcher bypasses LaunchServices by executing the binary directly.

If opening the app appears to do nothing, first inspect current processes:
  pgrep -lf LeanEdit.app/Contents/MacOS/LeanEdit
  lsappinfo list
  sample <current-pid> 1
Compare launch time, executable path and sampled version with Info.plist.
Save work and quit responsive instances. If a specific current PID is confirmed
hung and windowless, terminate that PID, then retry. Never reuse historical
PID 96924 blindly and do not broadly kill healthy editors with unsaved documents.

To force a new Finder-style instance, use the adjacent Open LeanEdit.command,
or run: open -n /absolute/path/to/LeanEdit.app
Read LeanEdit-Finder-startup.log beside that app. A successful open command
alone is not proof of a visible window. The diagnostic launcher remains available.

GRAPHITE ICON AND BUILD WORKFLOW

The supplied assets/4-graphite.png is converted to LeanEdit-graphite.icns
in multiple macOS icon sizes. The artwork and runtime code are unchanged; the
historical runtime version remained 1.0.4. Pillow is required only for building the icon.

Before compiling and again immediately before replacing dist/LeanEdit.app,
build.py checks processes against that exact executable path. It fails with
PID information if an instance is running. An inaccessible or malformed process
list is an error, never treated as evidence that no instance exists. This
protects both windowless stale instances and healthy editors with unsaved work.
The check is not an OS-wide lock; do not launch the target during a rebuild.

In restricted sessions where process inspection is unavailable:
  python3 SRC/BUILD/build.py --stage-only
This creates a new dist/LeanEdit-Graphite-<unique>/ release with the app,
ZIP and both launchers, without replacing the existing app. The latest release
path is recorded in .leanedit-build/last-staged-release.txt. Use --icon PATH
to select another 1024 x 1024 source PNG. Normal builds use assets/4-graphite.png.

TYPING FIX IN 1.0.3

The generic keyboard binding previously substituted Tk's %A value directly into
an expression. Ordinary letters were then parsed as bare Tcl expression tokens,
causing an Application Error popup. The binding now passes the character and
modifier state as arguments to a procedure, whose expression uses variables.
Regression tests run that exact procedure through the bundled Tcl interpreter
for ordinary text, whitespace, quotes, brackets, Unicode, shortcut modifiers,
and command-like strings. Real key-event checks were also added to the GUI suite.

Quit any older running LeanEdit instance, saving work first, and relaunch
using dist/Diagnose LeanEdit.command. The user confirmed that this launch
path opens the editor. The later stale-instance diagnosis above supersedes the
earlier uncertainty about Finder activation.

DESKTOP DIAGNOSTICS IN 1.0.2

At the time of 1.0.2, the user reported a macOS "not responding" popup after
the main-thread fix. The supplied November 17 investigation later traced those
retests to the stale 1.0 instance. Native tests alone do not verify Finder launch.

From Finder, double-click dist/Diagnose LeanEdit.command. This starts the
exact bundled executable directly, opens a Terminal window, and captures its
startup stages and errors in dist/LeanEdit-startup.log. It does not stop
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

BUILD (from the parent project directory)

  python3 rebuild.py

This rebuilds the app, runs native and build-guard tests, checks all 51 Lean
theorems, and compiles LeanEdit.pdf and answers.pdf. For only the app, use
python3 SRC/BUILD/build.py. In restricted sessions, use
python3 rebuild.py --stage-only to create a separate release.

Build prerequisites: Lean 4.35.0-rc3, Python 3 with Pillow, Apple Command Line
Tools, Homebrew GMP and
libuv static libraries, and Tcl/Tk 9.0.4. The build defaults to the already
installed ~/.elan/toolchains/leanprover--lean4---v4.35.0-rc3 and reuses Tcl/Tk
from vendor/tcltk-9.0.4. --toolchain and --tk-bundle override
those two locations. The Tcl bundle must contain libtcl9.0.dylib,
libtcl9tk9.0.dylib, _tcl_data, _tk_data and tcl9. Public Tcl 9.0.4 headers and
licenses are included in vendor/. No network downloads occur during the build.

The essential compilation steps are:

  lean -c .leanedit-build/native/LeanEdit.c SRC/LEAN/CODE/LeanEdit.lean
  leanc -O2 ... .leanedit-build/native/LeanEdit.c SRC/NATIVE/bridge.c ...

build.py supplies the include/library paths and SDK flags, packages the Tcl/Tk
runtime, runs native tests, signs the bundle locally and creates the ZIP.
It sets LEAN_CC=/usr/bin/clang because the bundled Lean compiler's default
header search excludes the macOS SDK headers needed by the GUI bridge.
The Lean runtime is statically linked. Static Homebrew GMP/libuv are used for
macOS 14 compatibility instead of the copies targeting macOS 15 in this Lean
installation. The finished executable dynamically loads only bundled Tcl/Tk
and Apple system libraries. Third-party license texts are in the app Resources.

TESTS

  dist/LeanEdit.app/Contents/MacOS/LeanEdit --self-test
  dist/LeanEdit.app/Contents/MacOS/LeanEdit --gui-self-test

108 native tests passed on macOS 14.6.1, covering main-thread startup and rejection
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
launcher; the supplied investigation now reports successful fresh LaunchServices launches.
This restricted session still cannot independently validate the desktop GUI.
When stdin is /dev/null (CI, scripts, launchd), macOS Tk sends stdout/stderr to
/dev/null. The GUI suite restores both after Tk starts, so its results and
failure messages stay visible, and one check guards that.

SOURCE REFERENCES

Lean C backend / FFI:
https://lean-lang.org/doc/reference/latest/Run-Time-Code/Foreign-Function-Interface/
https://lean-lang.org/doc/reference/latest/Elaboration-and-Compilation/
Lean main-thread switch (runtime/thread.cpp, run_with_thread_stack):
https://github.com/leanprover/lean4/blob/v4.35.0-rc3/src/runtime/thread.cpp
Tcl headers: https://github.com/tcltk/tcl/tree/core-9-0-4/generic
Tk runtime: https://github.com/tcltk/tk/tree/core-9-0-4

BUILD GUARD TESTS
  python3 -m unittest discover -s SRC/BUILD -p test_build_support.py
Nine process-guard tests are separate from the 108 native application tests.
