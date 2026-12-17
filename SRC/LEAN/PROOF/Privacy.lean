import SPEC.SPECS_FOR_HUMANS.«Privacy & Security».ExportPolicy
import SPEC.SPECS_FOR_HUMANS.«Privacy & Security».Clipboard
import SPEC.SECONDARY_SPECS.«Privacy & Security».ExportPolicy
import SPEC.SECONDARY_SPECS.«Privacy & Security».Clipboard
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

namespace LeanEditProofs

theorem local_export_rejected : LeanEditSpec.local_export_rejected := by
  unfold LeanEditSpec.local_export_rejected
  intro α body
  rfl

theorem unrestricted_export : LeanEditSpec.unrestricted_export := by
  unfold LeanEditSpec.unrestricted_export
  intro α body
  rfl

theorem local_shell_rejected : LeanEditSpec.local_shell_rejected := by
  unfold LeanEditSpec.local_shell_rejected
  intro command input cwd
  rfl

theorem local_print_rejected : LeanEditSpec.local_print_rejected := by
  unfold LeanEditSpec.local_print_rejected
  intro id
  rfl

theorem remote_file_rejected : LeanEditSpec.remote_file_rejected := by
  unfold LeanEditSpec.remote_file_rejected
  intro regular size
  simp [fileAllowed]

theorem admitted_file_is_local : LeanEditSpec.admitted_file_is_local := by
  unfold LeanEditSpec.admitted_file_is_local
  intro volumeLocal regular size h
  simp [fileAllowed] at h
  exact h.1.2

theorem local_clipboard_route : LeanEditSpec.local_clipboard_route := by
  unfold LeanEditSpec.local_clipboard_route
  intro α privateAction systemAction
  rfl

theorem local_clipboard_read : LeanEditSpec.local_clipboard_read := by
  unfold LeanEditSpec.local_clipboard_read
  rfl

theorem local_clipboard_write : LeanEditSpec.local_clipboard_write := by
  unfold LeanEditSpec.local_clipboard_write
  intro value
  rfl

theorem local_copy_private : LeanEditSpec.local_copy_private := by
  unfold LeanEditSpec.local_copy_private
  intro value deletion
  simp only [copyOrCutWithMode, setClipboardWithMode, clipboardRoute, Bool.false_eq_true, ↓reduceIte]
  funext world
  change EST.bind _ _ world = _
  unfold EST.bind
  cases h : withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value) world with
  | ok result next => cases result; rfl
  | error error next => rfl

theorem local_cut_private : LeanEditSpec.local_cut_private := by
  unfold LeanEditSpec.local_cut_private
  intro value deletion
  rfl

theorem tcl_private_clipboard_read : LeanEditSpec.tcl_private_clipboard_read := by
  unfold LeanEditSpec.tcl_private_clipboard_read
  intro unused
  simp [privateClipboardCall]

theorem tcl_private_clipboard_clear : LeanEditSpec.tcl_private_clipboard_clear := by
  unfold LeanEditSpec.tcl_private_clipboard_clear
  intro unused
  rfl

theorem tcl_private_clipboard_append : LeanEditSpec.tcl_private_clipboard_append := by
  intro value
  rfl

theorem local_clipboard_isolation : LeanEditSpec.local_clipboard_isolation := by
  unfold LeanEditSpec.local_clipboard_isolation
  exact ⟨local_clipboard_read, local_clipboard_write, local_copy_private,
    local_cut_private, tcl_private_clipboard_append⟩

theorem local_shell_and_print_rejected : LeanEditSpec.local_shell_and_print_rejected := by
  unfold LeanEditSpec.local_shell_and_print_rejected
  exact ⟨local_shell_rejected, local_print_rejected⟩

end LeanEditProofs
