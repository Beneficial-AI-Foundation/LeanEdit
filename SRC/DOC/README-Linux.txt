LeanEdit 1.4.3 for Linux (x86_64)
=================================

LeanEdit is a text editor. Its application logic is written in Lean 4 and
compiled to native code; Tcl/Tk draws the windows.

Store page, proofs and certificate: https://veriapps.org/apps/leanedit
Source code: https://github.com/Beneficial-AI-Foundation/LeanEdit
License: MIT (share/licenses/leanedit/LeanEdit-LICENSE). The other files in
share/licenses/leanedit/ cover Lean, Tcl/Tk and the libraries they use.

START
Unpack the archive anywhere and run LeanEdit/bin/LeanEdit, optionally with the
files to open. It needs an X11 desktop, or Wayland with XWayland. Nothing else
needs to be installed. share/applications/leanedit.desktop is a desktop entry
you can adapt if you want LeanEdit in your application menu.

LOCAL MODE
Local mode is on each time LeanEdit starts (Preferences > Local mode). While it
is on, Shell commands and Print are turned off, Copy and Paste use a clipboard
inside LeanEdit only, and files on network or FUSE file systems (NFS, SMB/CIFS,
sshfs, GVfs and similar) are refused. Turning it off asks first and lasts until
you quit.

SETTINGS
Preferences > "Save preference file" is on by default. Only four settings are
stored: line wrapping, status bar, font size and this switch, in
~/.config/leanedit.preferences. No document text, clipboard, searches or file
names are stored. LeanEdit writes no logs or automatic backups.

SAVING
LeanEdit normally replaces the file in one step. It writes in place to preserve
hard links or when the folder prevents replacement. If that write fails, it
tries to restore the original bytes. If LeanEdit warns the file may be damaged,
use Save As to save your edits elsewhere before closing the window.

ON LINUX
Shortcuts use Ctrl (Help > Keyboard Shortcuts lists them). Shell commands run
with /bin/sh, and Cancel stops the command's whole process group. Print opens a
preview in your browser with xdg-open.

WHAT IS PROVED
The promises listed on the store page are proved in Lean about the editor's Lean
code. The Linux and Tcl/Tk parts of the app are tested, not proved.

SELF-TEST
  LeanEdit/bin/LeanEdit --self-test
