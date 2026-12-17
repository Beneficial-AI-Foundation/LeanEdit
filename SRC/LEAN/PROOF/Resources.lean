import SPEC.SPECS_FOR_HUMANS.Stability.Resources
import SPEC.SECONDARY_SPECS.Stability.Resources
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

namespace LeanEditProofs

theorem budget_rejects_without_effects : LeanEditSpec.budget_rejects_without_effects := by
  unfold LeanEditSpec.budget_rejects_without_effects
  intro α used limit body h
  simp [withBudget, admitted, Nat.not_le.mpr h]

theorem budget_accepts : LeanEditSpec.budget_accepts := by
  unfold LeanEditSpec.budget_accepts
  intro α used limit body h
  simp [withBudget, admitted, h]

theorem admitted_iff : LeanEditSpec.admitted_iff := by
  unfold LeanEditSpec.admitted_iff
  intro used limit
  simp [admitted]

theorem admitted_sum_bounds : LeanEditSpec.admitted_sum_bounds := by
  unfold LeanEditSpec.admitted_sum_bounds
  intro used extra limit h
  have bound := (admitted_iff (used + extra) limit).mp h
  omega

theorem special_file_rejected : LeanEditSpec.special_file_rejected := by
  unfold LeanEditSpec.special_file_rejected
  intro localOnly volumeLocal size
  rfl

theorem oversized_file_rejected : LeanEditSpec.oversized_file_rejected := by
  unfold LeanEditSpec.oversized_file_rejected
  intro localOnly volumeLocal regular size h
  simp [fileAllowed, admitted, Nat.not_le.mpr h]

theorem admitted_file_size : LeanEditSpec.admitted_file_size := by
  unfold LeanEditSpec.admitted_file_size
  intro localOnly volumeLocal regular size h
  simp [fileAllowed, admitted] at h
  exact h.2

theorem admitted_file_regular : LeanEditSpec.admitted_file_regular := by
  unfold LeanEditSpec.admitted_file_regular
  intro localOnly volumeLocal regular size h
  simp [fileAllowed] at h
  exact h.1.1

theorem native_file_policy_connection : LeanEditSpec.native_file_policy_connection := by
  unfold LeanEditSpec.native_file_policy_connection
  intro localOnly volumeLocal regular size
  rfl

theorem bounded_append_rejects : LeanEditSpec.bounded_append_rejects := by
  unfold LeanEditSpec.bounded_append_rejects
  intro limit buffer chunk h
  simp [appendBounded, Nat.not_le.mpr h]

theorem bounded_append_content : LeanEditSpec.bounded_append_content := by
  unfold LeanEditSpec.bounded_append_content
  intro limit buffer out chunk h
  unfold appendBounded at h
  split at h
  · cases h; rfl
  · cases h

theorem bounded_append_size : LeanEditSpec.bounded_append_size := by
  unfold LeanEditSpec.bounded_append_size
  intro limit buffer out chunk h
  have bound := out.within
  rw [bounded_append_content limit buffer out chunk h, ByteArray.size_append] at bound
  exact bound

theorem file_allowed_iff : LeanEditSpec.file_allowed_iff := by
  intro localOnly volumeLocal regular size
  simp [fileAllowed, admitted, and_assoc]

theorem file_admission_safety : LeanEditSpec.file_admission_safety := by
  unfold LeanEditSpec.file_admission_safety
  exact ⟨oversized_file_rejected, special_file_rejected, file_allowed_iff⟩

theorem bounded_append_succeeds_iff : LeanEditSpec.bounded_append_succeeds_iff := by
  intro limit buffer chunk
  unfold appendBounded
  split <;> simp_all

theorem bounded_shell_output : LeanEditSpec.bounded_shell_output := by
  unfold LeanEditSpec.bounded_shell_output
  exact ⟨bounded_append_rejects, bounded_append_content,
    bounded_append_size, bounded_append_succeeds_iff⟩

end LeanEditProofs
