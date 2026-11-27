import SPEC.Privacy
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

end LeanEditProofs
