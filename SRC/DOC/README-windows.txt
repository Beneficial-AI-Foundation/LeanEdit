LeanEdit 1.3.0 for Windows (x86_64)

LeanEdit is a text editor whose application logic is written in Lean 4 and
compiled to native code. Tcl/Tk 9.0.4 (tcl90.dll, tcl9tk90.dll and lib\)
draws the windows and menus.

REQUIREMENTS
64-bit Windows 10 (version 1903) or later, or Windows Server 2022.

START
Unzip the folder and run LeanEdit.exe. Windows SmartScreen may warn the
first time you start LeanEdit.exe; the store page says how to allow it.
LeanEdit opens UTF-8 text files, with or without a byte-order mark, and
keeps their line endings (CRLF stays CRLF). Files that are not valid UTF-8
are refused.

SELF-TEST
In a Command Prompt in this folder:
  LeanEdit.exe --self-test | more
runs the native checks and ends with "... native Lean tests passed."

LOCAL MODE
Local mode is on each time LeanEdit starts. While it is on, Shell and Print
are refused, Copy, Cut and Paste use a private clipboard inside LeanEdit,
and files on UNC paths and network drives are refused. Turn it off under
Preferences > Local mode; LeanEdit asks you to confirm. Once a shell
command, Print or the system clipboard has been used, Local mode comes back
only after a restart. Local mode is an app setting, not a network sandbox:
other programs and cloud-synced folders are outside it. Shell commands run
with cmd.exe; Print opens a preview in the default browser.

SETTINGS
Settings are saved to %APPDATA%\LeanEdit.preferences: only the Save
preference file switch, line wrapping, status-bar visibility and font size.
Saving is on by default; turn it off under Preferences > Save preference
file. LeanEdit writes no document backups and no logs.

LIMITS
16 MiB per file, 8 MiB of editable text, 4 windows, 2 panes per window.

WHAT IS PROVED
Lean theorems cover selected operations, not the whole editor: saving an
accepted UTF-8 file without edits keeps its bytes, Save does not overwrite a
file that changed on disk unless you choose to, invalid UTF-8 is refused,
and the Local mode checks. The C bridge and Tcl/Tk are tested, not proved.

MORE
Source, proofs, manual and release notes:
https://github.com/Beneficial-AI-Foundation/LeanEdit
LeanEdit is MIT-licensed. The licenses of Lean, its libraries, Tcl, Tk and
the MinGW-w64 runtime are in licenses\.
