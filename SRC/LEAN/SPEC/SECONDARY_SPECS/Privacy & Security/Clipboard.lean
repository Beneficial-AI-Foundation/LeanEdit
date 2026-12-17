import CODE.LeanEdit

/-!
# Privacy & Security: Clipboard

Existing Local-mode clipboard routes. Native callbacks, the OS and other
programs remain outside a whole-machine confidentiality theorem.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
Local-mode clipboard operations execute only the supplied in-app action; the supplied
operating-system action is absent from the computation.
-/
def local_clipboard_route : Prop :=
  ∀ {α : Type} (privateAction systemAction : IO α), clipboardRoute true privateAction systemAction = privateAction

/--SECONDARY SPEC
The native bridge target used by Tcl clipboard get reads the same in-app clipboard
reference as the editor.
-/
def tcl_private_clipboard_read : Prop :=
  ∀ (unused : String), privateClipboardCall "get" unused = privateClipboard.get

/--SECONDARY SPEC
The native bridge target used by Tcl clipboard clear only clears the app-owned clipboard
reference.
-/
def tcl_private_clipboard_clear : Prop :=
  ∀ (unused : String), privateClipboardCall "clear" unused = (privateClipboard.set "" *> pure "")

/--SECONDARY SPEC
With Local mode on (the setting for limiting sharing), copied text is read from storage
inside this app, without accessing the shared clipboard used to copy and paste between
apps.
-/
def local_clipboard_read : Prop :=
  getClipboardWithMode true = privateClipboard.get

/--SECONDARY SPEC
With Local mode on, storing copied text first checks that it fits the size limit, then
stores it only inside this app.
-/
def local_clipboard_write : Prop :=
  ∀ (value : String), setClipboardWithMode true value = withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value)

/--SECONDARY SPEC
With Local mode on, Copy first checks that the selected text fits the size limit, then
stores it only inside this app. The selected text is not deleted.
-/
def local_copy_private : Prop :=
  ∀ (value : String) (deletion : IO Unit), copyOrCutWithMode true value false deletion = withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value)

/--SECONDARY SPEC
Cut in Local mode checks the text budget and stores text in the app-owned clipboard,
then runs the supplied deletion action. This equality does not establish what that
action does or whether it succeeds.
-/
def local_cut_private : Prop :=
  ∀ (value : String) (deletion : IO Unit), copyOrCutWithMode true value true deletion = (withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value) *> deletion)

/--SECONDARY SPEC
The Tcl-facing private clipboard append checks the combined UTF-8 byte count before updating the buffer.
-/
def tcl_private_clipboard_append : Prop :=
∀ (value : String),
    privateClipboardCall "append" value = (do
      let old ← privateClipboard.get
      withBudget (old.utf8ByteSize + value.utf8ByteSize) maxTextBytes (pure ())
      privateClipboard.set (old ++ value)
      pure "")

end LeanEditSpec
