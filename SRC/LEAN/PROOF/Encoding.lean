import SPEC.SPECS_FOR_HUMANS.Correctness.Encoding
import SPEC.SECONDARY_SPECS.Correctness.Encoding
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

namespace LeanEditProofs

theorem changed_bom_encoding : LeanEditSpec.changed_bom_encoding := by
  unfold LeanEditSpec.changed_bom_encoding
  intro doc text htext hbom
  simp [encodeDocument, htext, hbom, String.toByteArray_append]
  rfl

theorem changed_no_bom_encoding : LeanEditSpec.changed_no_bom_encoding := by
  unfold LeanEditSpec.changed_no_bom_encoding
  intro doc text htext hbom
  simp [encodeDocument, htext, hbom]

theorem changed_bom_prefix : LeanEditSpec.changed_bom_prefix := by
  unfold LeanEditSpec.changed_bom_prefix
  intro doc text htext hbom
  rw [changed_bom_encoding doc text htext hbom]
  exact ByteArray.extract_append_eq_left (by rfl)

theorem changed_bom_size : LeanEditSpec.changed_bom_size := by
  unfold LeanEditSpec.changed_bom_size
  intro doc text htext hbom
  rw [changed_bom_encoding doc text htext hbom, ByteArray.size_append]
  rfl

theorem edited_file_format : LeanEditSpec.edited_file_format := by
  unfold LeanEditSpec.edited_file_format
  exact ⟨changed_bom_encoding, changed_no_bom_encoding, changed_bom_prefix⟩

end LeanEditProofs
