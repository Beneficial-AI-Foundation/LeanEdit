import SPEC.SPECS_FOR_HUMANS.Correctness.FileIntegrity
import SPEC.SECONDARY_SPECS.Correctness.FileIntegrity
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

/-- The UTF-8 byte order mark EF BB BF is itself valid UTF-8 (the character U+FEFF). -/
private theorem bom_valid : (ByteArray.mk #[239,187,191]).IsValidUTF8 :=
  .intro ['\uFEFF'] (by decide)

/-- When the decoder sees a BOM, the file is the BOM followed by the content it decodes. -/
private theorem bom_split (bytes : ByteArray)
    (h : (decide (bytes.size ≥ 3) && bytes[0]! == 239 && bytes[1]! == 187 && bytes[2]! == 191) = true) :
    bytes = ByteArray.mk #[239,187,191] ++ bytes.extract 3 bytes.size := by
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq] at h
  obtain ⟨⟨⟨hs, h0⟩, h1⟩, h2⟩ := h
  have hp : bytes.extract 0 3 = ByteArray.mk #[239,187,191] := by
    apply ByteArray.ext
    apply Array.ext
    · simp; omega
    · intro i hi _
      simp at hi
      have : i = 0 ∨ i = 1 ∨ i = 2 := by omega
      rcases this with rfl | rfl | rfl
      · simp [getElem!_pos bytes 0 (by omega)] at h0; simp; exact h0
      · simp [getElem!_pos bytes 1 (by omega)] at h1; simp; exact h1
      · simp [getElem!_pos bytes 2 (by omega)] at h2; simp; exact h2
  rw [← hp, ByteArray.extract_append_extract, Nat.min_eq_left (by omega), Nat.max_eq_right hs,
    ByteArray.extract_zero_size]

/-- The pure decoder rejects invalid UTF-8, with or without a leading BOM: if the bytes
after a BOM were valid, the whole file would be valid too. -/
private theorem decode_data_invalid (path : String) (bytes : ByteArray) (h : ¬ bytes.IsValidUTF8) :
    decodeDocumentData path (some bytes) = .error "This file is not valid UTF-8. Nothing was changed." := by
  have none_of : ∀ c : ByteArray, (c = bytes ∨ bytes = ByteArray.mk #[239,187,191] ++ c) →
      String.fromUTF8? c = none := by
    intro c hc
    have : ¬ c.IsValidUTF8 := by
      intro hv; apply h
      rcases hc with rfl | hc
      · exact hv
      · rw [hc]; exact bom_valid.append hv
    simp [String.fromUTF8?, this]
  unfold decodeDocumentData
  by_cases hb : (decide (bytes.size ≥ 3) && bytes[0]! == 239 && bytes[1]! == 187 && bytes[2]! == 191) = true
  · simp only [hb, ite_true, none_of _ (Or.inr (bom_split bytes hb))]; rfl
  · simp only [hb, Bool.false_eq_true, ite_false, none_of bytes (Or.inl rfl)]; rfl

theorem invalid_utf8_rejected : LeanEditSpec.invalid_utf8_rejected := by
  unfold LeanEditSpec.invalid_utf8_rejected
  intro path bytes h
  simp [decodeDocument, decode_data_invalid path bytes h]

theorem library_invalid_utf8_rejected : LeanEditSpec.library_invalid_utf8_rejected := by
  intro bytes h
  simp [String.fromUTF8?, h]

theorem document_utf8_validity : LeanEditSpec.document_utf8_validity := by
  intro path raw
  simp only [decodeDocumentData]
  generalize (if raw.size ≥ 3 && raw[0]! == 239 && raw[1]! == 187 && raw[2]! == 191
    then raw.extract 3 raw.size else raw) = payload
  by_cases valid : payload.IsValidUTF8
  · have decode : String.fromUTF8? payload = some (String.fromUTF8 payload valid) := by
      simp [String.fromUTF8?, valid]
    exact iff_of_true ⟨_, by rw [decode]; rfl⟩ valid
  · have decode := library_invalid_utf8_rejected payload valid
    exact iff_of_false (by rw [decode]; rintro ⟨doc, h⟩; cases h) valid

theorem document_utf8_decoding : LeanEditSpec.document_utf8_decoding :=
  ⟨document_utf8_validity, library_invalid_utf8_rejected⟩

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


theorem prepare_save_ok_iff : LeanEditSpec.prepare_save_ok_iff := by
  intro doc text path bytes saved
  constructor
  · intro h
    dsimp only [prepareSave] at h
    split at h
    · cases h
    · split at h
      · cases h
        exact ⟨rfl, by assumption, by assumption⟩
      · cases h
  · rintro ⟨rfl, decoded, sameText⟩
    simp [prepareSave, decoded, sameText]

private theorem completes_bind {α β : Type} (action : IO α) (next : α → IO β) (value : β)
    (h : LeanEditSpec.IOCompletes (action >>= next) value) :
    ∃ intermediate, LeanEditSpec.IOCompletes action intermediate ∧
      LeanEditSpec.IOCompletes (next intermediate) value := by
  obtain ⟨before, after, h⟩ := h
  change EST.bind action next before = .ok value after at h
  unfold EST.bind at h
  cases step : action before with
  | error error world => simp [step] at h
  | ok intermediate world =>
    exact ⟨intermediate, ⟨before, world, step⟩, ⟨world, after, by simpa [step] using h⟩⟩

private theorem completes_pure {α : Type} (a b : α)
    (h : LeanEditSpec.IOCompletes (pure a) b) : a = b := by
  obtain ⟨before, after, h⟩ := h
  change EST.Out.ok a before = EST.Out.ok b after at h
  cases h
  rfl

private theorem completes_throw {α : Type} (error : IO.Error) (value : α) :
    ¬ LeanEditSpec.IOCompletes (throw error) value := by
  rintro ⟨before, after, h⟩
  change EST.Out.error error before = EST.Out.ok value after at h
  cases h

private theorem completes_budget {α : Type} (used limit : Nat) (body : IO α) (value : α)
    (h : LeanEditSpec.IOCompletes (withBudget used limit body) value) : used ≤ limit := by
  unfold withBudget at h
  split at h
  · simpa [admitted] using (by assumption : admitted used limit = true)
  · exact False.elim (completes_throw _ _ h)

theorem prepared_save_reloads : LeanEditSpec.prepared_save_reloads := by
  unfold LeanEditSpec.prepared_save_reloads
  intro doc text path bytes saved h
  exact ((prepare_save_ok_iff doc text path bytes saved).mp h).2.1

theorem prepared_save_preserves_text : LeanEditSpec.prepared_save_preserves_text := by
  unfold LeanEditSpec.prepared_save_preserves_text
  intro doc text path bytes saved h
  exact ((prepare_save_ok_iff doc text path bytes saved).mp h).2.2

theorem prepared_save_remembers_bytes : LeanEditSpec.prepared_save_remembers_bytes := by
  unfold LeanEditSpec.prepared_save_remembers_bytes
  intro doc text path bytes saved h
  exact decode_records_original path bytes saved (prepared_save_reloads doc text path bytes saved h)

theorem decoded_document_path : LeanEditSpec.decoded_document_path := by
  unfold LeanEditSpec.decoded_document_path
  intro path bytes doc h
  simp only [decodeDocumentData] at h
  split at h
  · change Except.ok _ = Except.ok doc at h
    cases h
    rfl
  · cases h

theorem lossless_writer_result : LeanEditSpec.lossless_writer_result := by
  unfold LeanEditSpec.lossless_writer_result
  intro writer doc text path saved h
  unfold saveLosslessWith at h
  cases hp : prepareSave doc text path with
  | error message =>
    rw [hp] at h
    exact False.elim (completes_throw _ _ h)
  | ok pair =>
    rw [hp] at h
    obtain ⟨bytes, expected⟩ := pair
    unfold commitPreparedSave at h
    obtain ⟨u, _, result⟩ := completes_bind _ _ _ h
    have equal := completes_pure expected saved result
    subst saved
    have decoded := prepared_save_reloads doc text path bytes expected hp
    exact ⟨bytes, decode_records_original _ _ _ decoded, decoded,
      prepared_save_preserves_text _ _ _ _ _ hp, decoded_document_path _ _ _ decoded⟩

theorem successful_save_certificate : LeanEditSpec.successful_save_certificate := by
  unfold LeanEditSpec.successful_save_certificate
  intro doc text path overwrite saved h
  unfold saveDocument at h
  obtain ⟨resolved, _, h⟩ := completes_bind _ _ _ h
  obtain ⟨existing, _, h⟩ := completes_bind _ _ _ h
  by_cases conflict : (!overwrite && existing != (if resolved == doc.path then doc.original else none)) = true
  · simp only [saveCheckedBody, conflict] at h
    exact False.elim (completes_throw _ _ h)
  · simp only [saveCheckedBody, conflict] at h
    obtain ⟨result, budget, h⟩ := completes_bind _ _ _ h
    have bound := completes_budget _ _ _ _ budget
    obtain ⟨bytes, original, decoded, sameText, samePath⟩ := lossless_writer_result _ _ _ _ _ h
    refine ⟨bytes, original, ?_, sameText, ?_⟩
    · rw [samePath]
      exact decoded
    · rw [sameText]
      exact bound


theorem saved_file_unchanged_reload : LeanEditSpec.saved_file_unchanged_reload := by
  unfold LeanEditSpec.saved_file_unchanged_reload
  intro doc text path overwrite saved bytes before resolved read hs original hc hr
  obtain ⟨written, hw, hd, _, bound⟩ := successful_save_certificate _ _ _ _ _ hs
  have eq : written = bytes := Option.some.inj (hw.symm.trans original)
  subst written
  have decode := successful_decode_io saved.path (some bytes) saved hd
  unfold openDocument
  change EST.bind (canonical saved.path) _ before = .ok saved read
  unfold EST.bind
  rw [hc]
  change EST.bind (readOptional saved.path) _ resolved = .ok saved read
  unfold EST.bind
  rw [hr]
  change (decodeDocument saved.path (some bytes) >>= _) read = .ok saved read
  rw [decode]
  change withBudget saved.text.utf8ByteSize maxTextBytes (pure saved) read = .ok saved read
  simp [withBudget, admitted, bound]
  rfl


theorem unedited_prepare_exact : LeanEditSpec.unedited_prepare_exact := by
  intro path raw doc decoded
  exact (prepare_save_ok_iff doc doc.text path raw doc).mpr
    ⟨(loaded_unchanged_bytes path raw doc decoded).symm, decoded, rfl⟩

theorem save_and_reload_preserves_document : LeanEditSpec.save_and_reload_preserves_document := by
  unfold LeanEditSpec.save_and_reload_preserves_document
  exact ⟨successful_save_certificate, saved_file_unchanged_reload, prepare_save_ok_iff⟩

theorem unedited_document_roundtrip : LeanEditSpec.unedited_document_roundtrip := by
  unfold LeanEditSpec.unedited_document_roundtrip
  exact ⟨loaded_unchanged_bytes, unchanged_reload_io, unedited_prepare_exact⟩

end LeanEditProofs
