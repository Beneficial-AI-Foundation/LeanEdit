import SPEC.Correctness.SPECS_FOR_HUMANS.SaveSafety
import SPEC.Correctness.SECONDARY_SPECS.SaveSafety
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

namespace LeanEditProofs
open LeanEditSpec (expectedBytes saveConflict checkedSave)

private theorem byteArray_beq_iff (a b : ByteArray) : (a == b) = true ↔ a = b := by
  change (a.data == b.data) = true ↔ a = b
  simp [ByteArray.ext_iff]

local instance : LawfulBEq ByteArray where
  eq_of_beq := fun h => (byteArray_beq_iff _ _).mp h
  rfl := (byteArray_beq_iff _ _).mpr rfl

theorem saveDocument_decomposition : LeanEditSpec.saveDocument_decomposition := by
  unfold LeanEditSpec.saveDocument_decomposition
  intro doc text path overwrite
  rfl

theorem conflict_iff : LeanEditSpec.conflict_iff := by
  unfold LeanEditSpec.conflict_iff
  intro doc path existing overwrite
  cases overwrite <;> simp [saveConflict]

theorem same_path_conflict_iff : LeanEditSpec.same_path_conflict_iff := by
  unfold LeanEditSpec.same_path_conflict_iff
  intro doc existing
  simp [saveConflict, expectedBytes]

theorem save_as_existing_conflicts : LeanEditSpec.save_as_existing_conflicts := by
  unfold LeanEditSpec.save_as_existing_conflicts
  intro doc path raw hpath
  simp [saveConflict, expectedBytes, hpath]

theorem deleted_file_conflicts : LeanEditSpec.deleted_file_conflicts := by
  unfold LeanEditSpec.deleted_file_conflicts
  intro doc raw horiginal
  simp [saveConflict, expectedBytes, horiginal]

theorem new_file_allowed : LeanEditSpec.new_file_allowed := by
  unfold LeanEditSpec.new_file_allowed
  intro doc horiginal
  simp [saveConflict, expectedBytes, horiginal]

theorem explicit_overwrite_allowed : LeanEditSpec.explicit_overwrite_allowed := by
  unfold LeanEditSpec.explicit_overwrite_allowed
  intro doc path existing
  simp [saveConflict]

theorem rejected_save_is_error : LeanEditSpec.rejected_save_is_error := by
  unfold LeanEditSpec.rejected_save_is_error
  intro doc text path existing overwrite h
  change (if saveConflict doc path existing overwrite then _ else _) = _
  simp [h]

theorem save_conflict_protection : LeanEditSpec.save_conflict_protection := by
  unfold LeanEditSpec.save_conflict_protection
  exact ⟨rejected_save_is_error, conflict_iff, same_path_conflict_iff, save_as_existing_conflicts, deleted_file_conflicts⟩

theorem save_conflict_admission : LeanEditSpec.save_conflict_admission := by
  unfold LeanEditSpec.save_conflict_admission
  exact ⟨new_file_allowed, explicit_overwrite_allowed⟩

end LeanEditProofs
