import CODE.LeanEdit

/-!
# 3. Local-mode privacy: block application export routes

These specifications cover private in-app clipboard routes, effect-free Shell and Print rejection, and the local-volume admission policy. The Lean routes are proved; C/Tcl integration is tested. Native IO, OS paging, cloud sync and other programs remain outside a machine-wide confidentiality theorem.
-/

namespace LeanEditSpec

/--
With Local mode enabled, the actual Shell entry point returns the Local-mode error
without launching its command.
-/
def local_shell_rejected : Prop :=
  ∀ (command input : String) (cwd : Option System.FilePath),
    launchShellWithMode true command input cwd = throw localError

/--
With Local mode enabled, the actual Print entry point returns the Local-mode error
without running the print body.
-/
def local_print_rejected : Prop :=
  ∀ (id : String),
    printTextWithMode true id = throw localError

/--
The file-admission policy refuses a volume marked non-local whenever Local mode is
enabled.
-/
def remote_file_rejected : Prop :=
  ∀ (regular : Bool) (size : Nat),
    fileAllowed true false regular size = false

/--
If the Local-mode file policy accepts a request, the supplied volume metadata must mark
that volume as local.
-/
def admitted_file_is_local : Prop :=
  ∀ (volumeLocal regular : Bool) (size : Nat)
    (_h : fileAllowed true volumeLocal regular size = true),
    volumeLocal = true

/--
The general Local-mode export gate returns an error without executing the supplied IO
action.
-/
def local_export_rejected : Prop :=
  ∀ {α : Type} (body : IO α),
    withExport true body = throw localError

/--
When Local mode is disabled, the export gate passes through the supplied IO action
unchanged.
-/
def unrestricted_export : Prop :=
  ∀ {α : Type} (body : IO α),
    withExport false body = body

/--
Local-mode clipboard operations execute only the supplied in-app action; the supplied
operating-system action is absent from the computation.
-/
def local_clipboard_route : Prop :=
  ∀ {α : Type} (privateAction systemAction : IO α), clipboardRoute true privateAction systemAction = privateAction

/--
The actual Local-mode clipboard reader reads the app-owned memory reference, without
calling the OS clipboard command.
-/
def local_clipboard_read : Prop :=
  getClipboardWithMode true = privateClipboard.get

/--
The actual Local-mode clipboard writer checks the text budget and then writes only the
app-owned memory reference, without invoking the OS clipboard command.
-/
def local_clipboard_write : Prop :=
  ∀ (value : String), setClipboardWithMode true value = withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value)

/--
Copy in Local mode stores the selected value in the app-owned clipboard. It neither
invokes the system-clipboard branch nor deletes the selection.
-/
def local_copy_private : Prop :=
  ∀ (value : String) (deletion : IO Unit), copyOrCutWithMode true value false deletion = withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value)

/--
Cut in Local mode first stores text in the private clipboard, then performs the supplied
selection deletion. The clipboard step has no OS clipboard call; the native widget
deletion remains trusted.
-/
def local_cut_private : Prop :=
  ∀ (value : String) (deletion : IO Unit), copyOrCutWithMode true value true deletion = (withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value) *> deletion)

/--
The native bridge target used by Tcl clipboard get reads the same in-app clipboard
reference as the editor.
-/
def tcl_private_clipboard_read : Prop :=
  ∀ (unused : String), privateClipboardCall "get" unused = privateClipboard.get

/--
The native bridge target used by Tcl clipboard clear only clears the app-owned clipboard
reference.
-/
def tcl_private_clipboard_clear : Prop :=
  ∀ (unused : String), privateClipboardCall "clear" unused = (privateClipboard.set "" *> pure "")

end LeanEditSpec
