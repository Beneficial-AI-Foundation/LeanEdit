LeanEdit 1.3.0 for Windows (x86_64)
===================================

LeanEdit is a text editor. Its application logic is written in Lean 4 and
compiled to native code; Tcl/Tk draws the windows.

Store page, proofs and certificate: https://veriapps.org/apps/leanedit
Source code: https://github.com/Beneficial-AI-Foundation/LeanEdit
License: MIT (licenses\LeanEdit-LICENSE). The other files in licenses\ cover
Lean, Tcl/Tk and the libraries they use.

START
Unzip the folder anywhere and open LeanEdit.exe. Windows 10 (version 1903) or
later. Nothing else needs to be installed. LeanEdit.exe is not
Authenticode-signed, so Windows may warn before the first start.

LOCAL MODE
Local mode is on each time LeanEdit starts (Preferences > Local mode). While it
is on, Shell commands and Print are turned off, Copy and Paste use a clipboard
inside LeanEdit only, and files on network drives and UNC paths are refused.
Turning it off asks first and lasts until you quit.

SETTINGS
Preferences > "Save preference file" is on by default. Only four settings are
stored: line wrapping, status bar, font size and this switch, in
%USERPROFILE%\.config\leanedit.preferences (or below HOME if that variable is
set). No document text, clipboard, searches or file names are stored. LeanEdit
writes no logs or automatic backups.

ON WINDOWS
Shortcuts use Ctrl (Help > Keyboard Shortcuts lists them). Shell commands run
with cmd.exe and their output must be UTF-8; for a command that prints non-ASCII
text, start it with "chcp 65001 >nul & ". Cancel ends the command's whole
process tree. Print opens a preview in your default browser.

WHAT IS PROVED
The promises listed on the store page are proved in Lean about the editor's Lean
code. The Windows and Tcl/Tk parts of the app are tested, not proved.

SELF-TEST
  LeanEdit.exe --self-test | more
