import SPEC.FileIntegrity
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

namespace LeanEditProofs

theorem unchanged_bytes : LeanEditSpec.unchanged_bytes := by
  unfold LeanEditSpec.unchanged_bytes
  intro doc raw h
  simp [encodeDocument, h]

theorem unchanged_without_original : LeanEditSpec.unchanged_without_original := by
  unfold LeanEditSpec.unchanged_without_original
  intro doc h
  simp [encodeDocument, h]

theorem utf8_roundtrip : LeanEditSpec.utf8_roundtrip := by
  unfold LeanEditSpec.utf8_roundtrip
  intro text
  simp [String.fromUTF8?, String.isValidUTF8, String.fromUTF8]

theorem invalid_utf8_rejected : LeanEditSpec.invalid_utf8_rejected := by
  unfold LeanEditSpec.invalid_utf8_rejected
  intro bytes h
  simp [String.fromUTF8?, h]

theorem absent_document_is_empty : LeanEditSpec.absent_document_is_empty := by
  unfold LeanEditSpec.absent_document_is_empty
  intro path
  rfl

theorem decode_records_original : LeanEditSpec.decode_records_original := by
  unfold LeanEditSpec.decode_records_original
  intro path raw doc h
  simp only [decodeDocumentData] at h
  split at h
  · change Except.ok _ = Except.ok doc at h
    cases h
    rfl
  · cases h

theorem loaded_unchanged_bytes : LeanEditSpec.loaded_unchanged_bytes := by
  unfold LeanEditSpec.loaded_unchanged_bytes
  intro path raw doc h
  exact unchanged_bytes doc raw (decode_records_original path raw doc h)

theorem unchanged_reload : LeanEditSpec.unchanged_reload := by
  unfold LeanEditSpec.unchanged_reload
  intro path raw doc h
  rw [loaded_unchanged_bytes path raw doc h]
  exact h

theorem successful_decode_io : LeanEditSpec.successful_decode_io := by
  unfold LeanEditSpec.successful_decode_io
  intro path raw doc h
  simp [decodeDocument, h]

theorem unchanged_reload_io : LeanEditSpec.unchanged_reload_io := by
  unfold LeanEditSpec.unchanged_reload_io
  intro path raw doc h
  exact successful_decode_io _ _ _ (unchanged_reload path raw doc h)

end LeanEditProofs
