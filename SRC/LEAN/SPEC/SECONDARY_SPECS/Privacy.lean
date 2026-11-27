import CODE.LeanEdit

/-!
# Supporting specifications: Privacy

Generic export/clipboard gates, local-volume metadata facts and native clipboard callback contracts supporting the user-facing privacy promises.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
If the Local-mode file policy accepts a request, the supplied volume metadata must mark
that volume as local.
-/
def admitted_file_is_local : Prop :=
  ∀ (volumeLocal regular : Bool) (size : Nat)
    (_h : fileAllowed true volumeLocal regular size = true),
    volumeLocal = true


/--SECONDARY SPEC
The general Local-mode export gate returns an error without executing the supplied IO
action.
-/
def local_export_rejected : Prop :=
  ∀ {α : Type} (body : IO α),
    withExport true body = throw localError


/--SECONDARY SPEC
When Local mode is disabled, the export gate passes through the supplied IO action
unchanged.
-/
def unrestricted_export : Prop :=
  ∀ {α : Type} (body : IO α),
    withExport false body = body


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

end LeanEditSpec
