import LeanEdit
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

/- Proofs about the actual imported editor. No application code is duplicated
   for encoding/slicing. checkedSave names the existing post-read save body;
   saveDocument_decomposition proves the connection definitionally. -/
namespace LeanEditProofs

private theorem byteArray_beq_iff (a b : ByteArray) : (a == b) = true ↔ a = b := by
  change (a.data == b.data) = true ↔ a = b
  simp [ByteArray.ext_iff]

local instance : LawfulBEq ByteArray where
  eq_of_beq := fun h => (byteArray_beq_iff _ _).mp h
  rfl := (byteArray_beq_iff _ _).mpr rfl

-- P1: exact preservation, independently of encoding, size, or line endings.
theorem unchanged_bytes (doc : Document) (raw : ByteArray)
    (h : doc.original = some raw) : encodeDocument doc doc.text = raw := by
  simp [encodeDocument, h]

theorem unchanged_without_original (doc : Document)
    (h : doc.original = none) : encodeDocument doc doc.text = doc.text.toUTF8 := by
  simp [encodeDocument, h]

-- P2: the policy and post-read save body are definitionally the application's.
def expectedBytes (doc : Document) (path : String) : Option ByteArray :=
  if path == doc.path then doc.original else none

def saveConflict (doc : Document) (path : String)
    (existing : Option ByteArray) (overwrite : Bool) : Bool :=
  !overwrite && existing != expectedBytes doc path

def checkedSave (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool) : IO Document := do
  if saveConflict doc path existing overwrite then
    throw <| IO.userError "CONFLICT: file changed on disk or destination already exists."
  withBudget text.utf8ByteSize maxTextBytes (pure ())
  let bytes := encodeDocument doc text
  atomicWrite path bytes
  return {doc with path,text,original:=some bytes}

theorem saveDocument_decomposition (doc : Document) (text path : String) (overwrite : Bool) :
    saveDocument doc text path overwrite = (do
      let path ← canonical path
      let existing ← readOptional path
      checkedSave doc text path existing overwrite) := by
  rfl

theorem conflict_iff (doc : Document) (path : String)
    (existing : Option ByteArray) (overwrite : Bool) :
    saveConflict doc path existing overwrite = true ↔
      overwrite = false ∧ existing ≠ expectedBytes doc path := by
  cases overwrite <;> simp [saveConflict]

theorem same_path_conflict_iff (doc : Document) (existing : Option ByteArray) :
    saveConflict doc doc.path existing false = true ↔ existing ≠ doc.original := by
  simp [conflict_iff, expectedBytes]

theorem save_as_existing_conflicts (doc : Document) (path : String) (raw : ByteArray)
    (hpath : path ≠ doc.path) : saveConflict doc path (some raw) false = true := by
  simp [saveConflict, expectedBytes, hpath]

theorem deleted_file_conflicts (doc : Document) (raw : ByteArray)
    (horiginal : doc.original = some raw) : saveConflict doc doc.path none false = true := by
  simp [saveConflict, expectedBytes, horiginal]

theorem new_file_allowed (doc : Document) (horiginal : doc.original = none) :
    saveConflict doc doc.path none false = false := by
  simp [saveConflict, expectedBytes, horiginal]

theorem explicit_overwrite_allowed (doc : Document) (path : String) (existing : Option ByteArray) :
    saveConflict doc path existing true = false := by
  simp [saveConflict]

theorem rejected_save_is_error (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool)
    (h : saveConflict doc path existing overwrite = true) :
    checkedSave doc text path existing overwrite =
      (throw (IO.userError "CONFLICT: file changed on disk or destination already exists.") : IO Document) := by
  simp [checkedSave, h]
  rfl

-- P3: the changed-document branch emits a real UTF-8 BOM prefix.
theorem changed_bom_encoding (doc : Document) (text : String)
    (htext : text ≠ doc.text) (hbom : doc.bom = true) :
    encodeDocument doc text =
      ByteArray.mk #[239,187,191] ++ (text.replace "\n" doc.newline).toUTF8 := by
  simp [encodeDocument, htext, hbom, String.toByteArray_append]
  rfl

theorem changed_no_bom_encoding (doc : Document) (text : String)
    (htext : text ≠ doc.text) (hbom : doc.bom = false) :
    encodeDocument doc text = (text.replace "\n" doc.newline).toUTF8 := by
  simp [encodeDocument, htext, hbom]

theorem changed_bom_prefix (doc : Document) (text : String)
    (htext : text ≠ doc.text) (hbom : doc.bom = true) :
    (encodeDocument doc text).extract 0 3 = ByteArray.mk #[239,187,191] := by
  rw [changed_bom_encoding doc text htext hbom]
  exact ByteArray.extract_append_eq_left (by rfl)

theorem changed_bom_size (doc : Document) (text : String)
    (htext : text ≠ doc.text) (hbom : doc.bom = true) :
    (encodeDocument doc text).size = 3 + (text.replace "\n" doc.newline).toUTF8.size := by
  rw [changed_bom_encoding doc text htext hbom, ByteArray.size_append]
  rfl

-- P4: the decoder primitive rejects all invalid UTF-8, not just FF FE.
-- These do not yet prove BOM stripping or newline normalization in decodeDocument.
theorem utf8_roundtrip (text : String) :
    String.fromUTF8? text.toUTF8 = some text := by
  simp [String.fromUTF8?, String.isValidUTF8, String.fromUTF8]

theorem invalid_utf8_rejected (bytes : ByteArray) (h : ¬ bytes.IsValidUTF8) :
    String.fromUTF8? bytes = none := by
  simp [String.fromUTF8?, h]

theorem absent_document_is_empty (path : String) :
    decodeDocument path none = pure ({path} : Document) := by
  rfl

-- Supporting navigation/editing bounds; these are not whole word-navigation proofs.
theorem slice_length (text : String) (first last : Nat) :
    (charSlice text first last).length = min (last-first) (text.length-first) := by
  simp [charSlice, String.length_toList]

theorem slice_bounded (text : String) (first last : Nat) :
    (charSlice text first last).length ≤ last-first := by
  rw [slice_length]
  exact Nat.min_le_left _ _

theorem slice_no_growth (text : String) (first last : Nat) :
    (charSlice text first last).length ≤ text.length := by
  rw [slice_length]
  omega

theorem slice_reversed_empty (text : String) (first last : Nat) (h : last ≤ first) :
    charSlice text first last = "" := by
  simp [charSlice, Nat.sub_eq_zero_of_le h]


-- Successful loading records the exact input, including BOM and mixed newlines.
theorem decode_records_original (path : String) (raw : ByteArray) (doc : Document)
    (h : decodeDocumentData path (some raw) = .ok doc) : doc.original = some raw := by
  simp only [decodeDocumentData] at h
  split at h
  · change Except.ok _ = Except.ok doc at h
    cases h
    rfl
  · cases h

-- Full decoder -> encoder connection, for every file the decoder accepts.
theorem loaded_unchanged_bytes (path : String) (raw : ByteArray) (doc : Document)
    (h : decodeDocumentData path (some raw) = .ok doc) :
    encodeDocument doc doc.text = raw := by
  exact unchanged_bytes doc raw (decode_records_original path raw doc h)

-- Reloading those bytes at the same path recovers the entire decoded document.
theorem unchanged_reload (path : String) (raw : ByteArray) (doc : Document)
    (h : decodeDocumentData path (some raw) = .ok doc) :
    decodeDocumentData path (some (encodeDocument doc doc.text)) = .ok doc := by
  rw [loaded_unchanged_bytes path raw doc h]
  exact h

theorem successful_decode_io (path : String) (raw : Option ByteArray) (doc : Document)
    (h : decodeDocumentData path raw = .ok doc) :
    decodeDocument path raw = pure doc := by
  simp [decodeDocument, h]

theorem unchanged_reload_io (path : String) (raw : ByteArray) (doc : Document)
    (h : decodeDocumentData path (some raw) = .ok doc) :
    decodeDocument path (some (encodeDocument doc doc.text)) = pure doc := by
  exact successful_decode_io _ _ _ (unchanged_reload path raw doc h)

private theorem dropWhile_length_le (p : Char → Bool) (xs : List Char) :
    (xs.dropWhile p).length ≤ xs.length := by
  have h := congrArg List.length (List.takeWhile_append_dropWhile (p := p) (l := xs))
  simp only [List.length_append] at h
  omega

theorem word_forward_bounds (text : String) (offset : Nat) :
    min offset text.length ≤ wordBoundary text offset true ∧
    wordBoundary text offset true ≤ text.length := by
  unfold wordBoundary wordBoundaryBy
  simp only [↓reduceIte, String.length_toList]
  have h₁ := dropWhile_length_le (fun c => isWordChar c.val)
    (text.toList.drop (min offset text.length))
  have h₂ := dropWhile_length_le (fun c => !isWordChar c.val)
    ((text.toList.drop (min offset text.length)).dropWhile (fun c => isWordChar c.val))
  simp only [List.length_drop, String.length_toList] at h₁
  omega

theorem word_backward_bounds (text : String) (offset : Nat) :
    wordBoundary text offset false ≤ min offset text.length := by
  unfold wordBoundary wordBoundaryBy
  simp only [Bool.false_eq_true, ↓reduceIte, String.length_toList]
  have h₁ := dropWhile_length_le (fun c => !isWordChar c.val)
    (text.toList.take (min offset text.length)).reverse
  have h₂ := dropWhile_length_le (fun c => isWordChar c.val)
    ((text.toList.take (min offset text.length)).reverse.dropWhile (fun c => !isWordChar c.val))
  simp only [List.length_reverse, List.length_take, String.length_toList] at h₁
  omega

theorem word_navigation_bounded (text : String) (offset : Nat) (forward : Bool) :
    wordBoundary text offset forward ≤ text.length := by
  cases forward
  · exact Nat.le_trans (word_backward_bounds text offset) (Nat.min_le_right _ _)
  · exact (word_forward_bounds text offset).2

theorem indent_line_zero (line : String) : indentLine line 0 = line := by
  simp [indentLine]


theorem indent_zero (text : String) : indentText text 0 = text := by
  apply String.toList_inj.mp
  simp [indentText, indent_line_zero, join, String.toList_split_char,
    String.toList_intercalate, Function.comp_def, List.intercalate_splitOn]

theorem indent_line_roundtrip (line : String) (n : Nat) (hn : 0 < n) :
    indentLine (indentLine line ((n : Int))) (-(n : Int)) = line := by
  have hpos : (0 : Int) < (n : Int) := by omega
  have hneg : ¬ (0 : Int) < -(n : Int) := by omega
  have hne : (n : Int) ≠ 0 := by omega
  have hnegne : -(n : Int) ≠ 0 := by omega
  simp only [indentLine, beq_iff_eq, hne, hnegne, hpos, hneg, ↓reduceIte, Int.toNat_natCast,
    Int.natAbs_neg, Int.natAbs_natCast]
  have htab : (spaces n ++ line).startsWith '\t' = false := by
    obtain ⟨k, rfl⟩ := Nat.exists_eq_succ_of_ne_zero (by omega : n ≠ 0)
    simp [String.startsWith_char_eq_head?, spaces, List.replicate_succ]
  rw [htab]
  simp only [Bool.false_eq_true, ↓reduceIte]
  have hprefix : ((spaces n ++ line).toList.takeWhile (· == ' ')).length ≥ n := by
    simp [spaces, List.takeWhile_append_of_pos]
  rw [Nat.min_eq_left hprefix]
  apply String.toList_inj.mp
  simp [charSlice, spaces]
  exact List.take_of_length_le (by simp only [String.length_toList, Nat.le_refl])


private theorem split_lines_no_newline (xs : List Char) :
    ∀ line ∈ xs.splitOn '\n', '\n' ∉ line := by
  induction xs with
  | nil => simp
  | cons c cs ih =>
    rw [List.splitOn_cons_eq_ite_modifyHead]
    split
    · simp_all
    · cases h : cs.splitOn '\n' with
      | nil => simp
      | cons hd tl =>
        simp only [List.modifyHead_cons, List.mem_cons, forall_eq_or_imp]
        simp only [h, List.mem_cons, forall_eq_or_imp] at ih
        constructor
        · simp_all
          exact Ne.symm (by assumption)
        · exact ih.2

theorem indent_roundtrip (text : String) (n : Nat) (hn : 0 < n) :
    indentText (indentText text (n : Int)) (-(n : Int)) = text := by
  let lines := (text.split '\n').toList.map (·.copy)
  have hlines : ∀ line ∈ lines, '\n' ∉ line.toList := by
    simp only [lines, String.toList_split_char, List.mem_map]
    intro line ⟨chars, hm, heq⟩
    subst line
    simpa using split_lines_no_newline text.toList chars hm
  have hne : lines ≠ [] := by
    simp [lines, String.toList_split_char]
  have hpos : (0 : Int) < (n : Int) := by omega
  have hnz : (n : Int) ≠ 0 := by omega
  have hadded : ∀ line ∈ lines.map (fun line => indentLine line (n : Int)), '\n' ∉ line.toList := by
    intro line hm
    obtain ⟨original, ho, rfl⟩ := List.mem_map.mp hm
    simp only [indentLine, beq_iff_eq, hnz, hpos, ↓reduceIte, Int.toNat_natCast]
    simp [spaces, hlines original ho]
  have hsplit := String.toList_split_intercalate (c := '\n') hadded
  simp only [List.map_eq_nil_iff, hne, ↓reduceIte] at hsplit
  change ((("\n" : String).intercalate (lines.map (fun line => indentLine line (n : Int)))).split '\n').toList.map (·.copy) = lines.map (fun line => indentLine line (n : Int)) at hsplit
  change join (((join (lines.map (fun line => indentLine line (n : Int)))).split '\n').toList.map (·.copy) |>.map (fun line => indentLine line (-(n : Int)))) = text
  unfold join at *
  rw [hsplit]
  simp only [List.map_map, Function.comp_def, indent_line_roundtrip _ n hn]
  apply String.toList_inj.mp
  simp [lines, String.toList_split_char, String.toList_intercalate, Function.comp_def, List.intercalate_splitOn]


-- Rejection is an equality of IO computations: the supplied effect is absent.
theorem budget_rejects_without_effects {α : Type} (used limit : Nat)
    (body : IO α) (h : limit < used) :
    withBudget used limit body = throw budgetError := by
  simp [withBudget, admitted, Nat.not_le.mpr h]

theorem budget_accepts {α : Type} (used limit : Nat) (body : IO α)
    (h : used ≤ limit) : withBudget used limit body = body := by
  simp [withBudget, admitted, h]

theorem admitted_iff (used limit : Nat) : admitted used limit = true ↔ used ≤ limit := by
  simp [admitted]

theorem admitted_sum_bounds (used extra limit : Nat)
    (h : admitted (used+extra) limit = true) : used ≤ limit ∧ extra ≤ limit := by
  simp only [admitted_iff] at h
  omega

theorem local_export_rejected {α : Type} (body : IO α) :
    withExport true body = throw localError := by rfl

theorem unrestricted_export {α : Type} (body : IO α) :
    withExport false body = body := by rfl

theorem local_shell_rejected (command input : String) (cwd : Option System.FilePath) :
    launchShellWithMode true command input cwd = throw localError := by rfl

theorem local_print_rejected (id : String) :
    printTextWithMode true id = throw localError := by rfl

theorem remote_file_rejected (regular : Bool) (size : Nat) :
    fileAllowed true false regular size = false := by simp [fileAllowed]

theorem special_file_rejected (localOnly volumeLocal : Bool) (size : Nat) :
    fileAllowed localOnly volumeLocal false size = false := by rfl

theorem oversized_file_rejected (localOnly volumeLocal regular : Bool) (size : Nat)
    (h : maxFileBytes < size) : fileAllowed localOnly volumeLocal regular size = false := by
  simp [fileAllowed, admitted, Nat.not_le.mpr h]

theorem admitted_file_is_local (volumeLocal regular : Bool) (size : Nat)
    (h : fileAllowed true volumeLocal regular size = true) : volumeLocal = true := by
  simp [fileAllowed] at h
  exact h.1.2

theorem admitted_file_size (localOnly volumeLocal regular : Bool) (size : Nat)
    (h : fileAllowed localOnly volumeLocal regular size = true) : size ≤ maxFileBytes := by
  simp [fileAllowed, admitted] at h
  exact h.2

theorem admitted_file_regular (localOnly volumeLocal regular : Bool) (size : Nat)
    (h : fileAllowed localOnly volumeLocal regular size = true) : regular = true := by
  simp [fileAllowed] at h
  exact h.1.1

theorem native_file_policy_connection (localOnly volumeLocal regular : Bool) (size : USize) :
    nativeFileAllowed localOnly volumeLocal regular size =
      fileAllowed localOnly volumeLocal regular size.toNat := by rfl


theorem bounded_append_rejects (limit : Nat) (buffer : BoundedBytes limit) (chunk : ByteArray)
    (h : limit < buffer.data.size + chunk.size) :
    appendBounded buffer chunk = .error "Shell output exceeded 1 MiB; command stopped." := by
  simp [appendBounded, Nat.not_le.mpr h]

theorem bounded_append_content (limit : Nat) (buffer out : BoundedBytes limit) (chunk : ByteArray)
    (h : appendBounded buffer chunk = .ok out) : out.data = buffer.data ++ chunk := by
  unfold appendBounded at h
  split at h
  · cases h; rfl
  · cases h

theorem bounded_append_size (limit : Nat) (buffer out : BoundedBytes limit) (chunk : ByteArray)
    (h : appendBounded buffer chunk = .ok out) : buffer.data.size + chunk.size ≤ limit := by
  have bound := out.within
  rw [bounded_append_content limit buffer out chunk h, ByteArray.size_append] at bound
  exact bound

end LeanEditProofs

-- Dependency audit: standard logical axioms are reported, not hidden.
#print axioms LeanEditProofs.unchanged_bytes
#print axioms LeanEditProofs.unchanged_without_original
#print axioms LeanEditProofs.saveDocument_decomposition
#print axioms LeanEditProofs.conflict_iff
#print axioms LeanEditProofs.same_path_conflict_iff
#print axioms LeanEditProofs.save_as_existing_conflicts
#print axioms LeanEditProofs.deleted_file_conflicts
#print axioms LeanEditProofs.new_file_allowed
#print axioms LeanEditProofs.explicit_overwrite_allowed
#print axioms LeanEditProofs.rejected_save_is_error
#print axioms LeanEditProofs.changed_bom_encoding
#print axioms LeanEditProofs.changed_no_bom_encoding
#print axioms LeanEditProofs.changed_bom_prefix
#print axioms LeanEditProofs.changed_bom_size
#print axioms LeanEditProofs.utf8_roundtrip
#print axioms LeanEditProofs.invalid_utf8_rejected
#print axioms LeanEditProofs.absent_document_is_empty
#print axioms LeanEditProofs.slice_length
#print axioms LeanEditProofs.slice_bounded
#print axioms LeanEditProofs.slice_no_growth
#print axioms LeanEditProofs.slice_reversed_empty

#print axioms LeanEditProofs.decode_records_original
#print axioms LeanEditProofs.loaded_unchanged_bytes
#print axioms LeanEditProofs.unchanged_reload
#print axioms LeanEditProofs.successful_decode_io
#print axioms LeanEditProofs.unchanged_reload_io
#print axioms LeanEditProofs.word_forward_bounds
#print axioms LeanEditProofs.word_backward_bounds
#print axioms LeanEditProofs.word_navigation_bounded
#print axioms LeanEditProofs.indent_line_zero

#print axioms LeanEditProofs.indent_zero
#print axioms LeanEditProofs.indent_line_roundtrip

#print axioms LeanEditProofs.indent_roundtrip

#print axioms LeanEditProofs.budget_rejects_without_effects
#print axioms LeanEditProofs.budget_accepts
#print axioms LeanEditProofs.admitted_iff
#print axioms LeanEditProofs.admitted_sum_bounds
#print axioms LeanEditProofs.local_export_rejected
#print axioms LeanEditProofs.unrestricted_export
#print axioms LeanEditProofs.local_shell_rejected
#print axioms LeanEditProofs.local_print_rejected
#print axioms LeanEditProofs.remote_file_rejected
#print axioms LeanEditProofs.special_file_rejected
#print axioms LeanEditProofs.oversized_file_rejected
#print axioms LeanEditProofs.admitted_file_is_local
#print axioms LeanEditProofs.admitted_file_size
#print axioms LeanEditProofs.admitted_file_regular
#print axioms LeanEditProofs.native_file_policy_connection

#print axioms LeanEditProofs.bounded_append_rejects
#print axioms LeanEditProofs.bounded_append_content
#print axioms LeanEditProofs.bounded_append_size
