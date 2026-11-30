import EditorLean
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

/- Proofs about the actual imported editor. No application code is duplicated
   for encoding/slicing. checkedSave names the existing post-read save body;
   saveDocument_decomposition proves the connection definitionally. -/
namespace EditorLeanProofs

/-- Helper fact: two byte arrays count as equal under the editor's == comparison exactly when
    they hold the same bytes. The proofs about the conflict check below rely on this. -/
private theorem byteArray_beq_iff (a b : ByteArray) : (a == b) = true ↔ a = b := by
  change (a.data == b.data) = true ↔ a = b
  simp [ByteArray.ext_iff]

local instance : LawfulBEq ByteArray where
  eq_of_beq := fun h => (byteArray_beq_iff _ _).mp h
  rfl := (byteArray_beq_iff _ _).mpr rfl

-- P1: exact preservation, independently of encoding, size, or line endings.
/-- If a document was read from a file and its text has not been edited, saving writes back
    exactly the bytes that were read, byte for byte: the same encoding, byte-order mark and
    line endings, whatever they were. -/
theorem unchanged_bytes (doc : Document) (raw : ByteArray)
    (h : doc.original = some raw) : encodeDocument doc doc.text = raw := by
  simp [encodeDocument, h]

/-- If a document was not read from any file (a new document) and its text is unchanged, saving
    writes the text as plain UTF-8, with no byte-order mark and no line-ending conversion. -/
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
  let bytes := encodeDocument doc text
  atomicWrite path bytes
  return {doc with path,text,original:=some bytes}

/-- The editor's real save function does exactly three things in order: it resolves the target
    path to its full canonical form, reads whatever is on disk there now (if anything), and then
    runs checkedSave (the conflict check followed by the write). This ties the theorems below
    about checkedSave and saveConflict to the code the editor actually runs. -/
theorem saveDocument_decomposition (doc : Document) (text path : String) (overwrite : Bool) :
    saveDocument doc text path overwrite = (do
      let path ← canonical path
      let existing ← readOptional path
      checkedSave doc text path existing overwrite) := by
  rfl

/-- A save is refused as a conflict exactly when the user has not chosen to overwrite and what is
    on disk now differs from what the editor expects there: the bytes it originally read when
    saving back to the same file, or no file at all when saving to a different path. -/
theorem conflict_iff (doc : Document) (path : String)
    (existing : Option ByteArray) (overwrite : Bool) :
    saveConflict doc path existing overwrite = true ↔
      overwrite = false ∧ existing ≠ expectedBytes doc path := by
  cases overwrite <;> simp [saveConflict]

/-- When saving back to the file the document came from, without choosing to overwrite, the
    editor refuses exactly when the file on disk no longer matches the bytes it originally read,
    for example because another program changed, created or deleted it in the meantime. -/
theorem same_path_conflict_iff (doc : Document) (existing : Option ByteArray) :
    saveConflict doc doc.path existing false = true ↔ existing ≠ doc.original := by
  simp [conflict_iff, expectedBytes]

/-- "Save As" to a different path where a file already exists is always refused unless the user
    chooses to overwrite: the editor never silently replaces another file. -/
theorem save_as_existing_conflicts (doc : Document) (path : String) (raw : ByteArray)
    (hpath : path ≠ doc.path) : saveConflict doc path (some raw) false = true := by
  simp [saveConflict, expectedBytes, hpath]

/-- If the document was read from an existing file and that file has since been deleted, saving
    back to it without choosing to overwrite is refused as a conflict. -/
theorem deleted_file_conflicts (doc : Document) (raw : ByteArray)
    (horiginal : doc.original = some raw) : saveConflict doc doc.path none false = true := by
  simp [saveConflict, expectedBytes, horiginal]

/-- A new document (not read from any file) can be saved to its own path without a conflict
    when no file exists there yet. -/
theorem new_file_allowed (doc : Document) (horiginal : doc.original = none) :
    saveConflict doc doc.path none false = false := by
  simp [saveConflict, expectedBytes, horiginal]

/-- When the user explicitly chooses to overwrite, the conflict check never blocks the save,
    whatever is on disk. -/
theorem explicit_overwrite_allowed (doc : Document) (path : String) (existing : Option ByteArray) :
    saveConflict doc path existing true = false := by
  simp [saveConflict]

/-- When the conflict check fails, the save does nothing except stop with the "CONFLICT: file
    changed on disk or destination already exists." error. In particular nothing is written to
    disk. -/
theorem rejected_save_is_error (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool)
    (h : saveConflict doc path existing overwrite = true) :
    checkedSave doc text path existing overwrite =
      (throw (IO.userError "CONFLICT: file changed on disk or destination already exists.") : IO Document) := by
  simp [checkedSave, h]
  rfl

-- P3: the changed-document branch emits a real UTF-8 BOM prefix.
/-- When the text has been edited and the original file started with a UTF-8 byte-order mark,
    the saved bytes are the three byte-order-mark bytes (EF BB BF) followed by the text in UTF-8,
    with every line break converted back to the file's original line-ending style. -/
theorem changed_bom_encoding (doc : Document) (text : String)
    (htext : text ≠ doc.text) (hbom : doc.bom = true) :
    encodeDocument doc text =
      ByteArray.mk #[239,187,191] ++ (text.replace "\n" doc.newline).toUTF8 := by
  simp [encodeDocument, htext, hbom, String.toByteArray_append]
  rfl

/-- When the text has been edited and the original file had no byte-order mark, the saved bytes
    are just the text in UTF-8, with every line break converted back to the file's original
    line-ending style. No byte-order mark is added. -/
theorem changed_no_bom_encoding (doc : Document) (text : String)
    (htext : text ≠ doc.text) (hbom : doc.bom = false) :
    encodeDocument doc text = (text.replace "\n" doc.newline).toUTF8 := by
  simp [encodeDocument, htext, hbom]

/-- When the text has been edited and the original file started with a UTF-8 byte-order mark,
    the saved file still starts with that mark: its first three bytes are EF BB BF. -/
theorem changed_bom_prefix (doc : Document) (text : String)
    (htext : text ≠ doc.text) (hbom : doc.bom = true) :
    (encodeDocument doc text).extract 0 3 = ByteArray.mk #[239,187,191] := by
  rw [changed_bom_encoding doc text htext hbom]
  exact ByteArray.extract_append_eq_left (by rfl)

/-- When the text has been edited and the original file started with a UTF-8 byte-order mark,
    the saved file is exactly 3 bytes (the mark) longer than the encoded text: nothing else is
    added. -/
theorem changed_bom_size (doc : Document) (text : String)
    (htext : text ≠ doc.text) (hbom : doc.bom = true) :
    (encodeDocument doc text).size = 3 + (text.replace "\n" doc.newline).toUTF8.size := by
  rw [changed_bom_encoding doc text htext hbom, ByteArray.size_append]
  rfl

-- P4: the decoder primitive rejects all invalid UTF-8, not just FF FE.
-- These do not yet prove BOM stripping or newline normalization in decodeDocument.
/-- Any text, encoded as UTF-8 and decoded again by the decoder the editor uses when opening
    files, comes back exactly as it was. -/
theorem utf8_roundtrip (text : String) :
    String.fromUTF8? text.toUTF8 = some text := by
  simp [String.fromUTF8?, String.isValidUTF8, String.fromUTF8]

/-- Bytes that are not valid UTF-8 are rejected by the decoder the editor uses when opening
    files: it produces no text at all rather than a guessed or garbled one. (The editor then
    reports that the file is not valid UTF-8 and changes nothing.) -/
theorem invalid_utf8_rejected (bytes : ByteArray) (h : ¬ bytes.IsValidUTF8) :
    String.fromUTF8? bytes = none := by
  simp [String.fromUTF8?, h]

/-- Opening a path where no file exists gives an empty document for that path: no text, no
    original bytes on record, "\n" line endings and no byte-order mark. -/
theorem absent_document_is_empty (path : String) :
    decodeDocument path none = pure ({path} : Document) := by
  rfl

-- Supporting navigation/editing bounds; these are not whole word-navigation proofs.
/-- charSlice text first last, the editor's helper for cutting out the characters from position
    first up to (not including) position last, returns last - first characters, or fewer if
    the text ends before position last. (Used, for example, when removing indentation.) -/
theorem slice_length (text : String) (first last : Nat) :
    (charSlice text first last).length = min (last-first) (text.length-first) := by
  simp [charSlice, String.length_toList]

/-- A slice taken with charSlice never has more than last - first characters. -/
theorem slice_bounded (text : String) (first last : Nat) :
    (charSlice text first last).length ≤ last-first := by
  rw [slice_length]
  exact Nat.min_le_left _ _

/-- A slice taken with charSlice is never longer than the text it was taken from. -/
theorem slice_no_growth (text : String) (first last : Nat) :
    (charSlice text first last).length ≤ text.length := by
  rw [slice_length]
  omega

/-- Asking charSlice for a range whose end is at or before its start gives the empty string. -/
theorem slice_reversed_empty (text : String) (first last : Nat) (h : last ≤ first) :
    charSlice text first last = "" := by
  simp [charSlice, Nat.sub_eq_zero_of_le h]

end EditorLeanProofs

-- Dependency audit: standard logical axioms are reported, not hidden.
#print axioms EditorLeanProofs.unchanged_bytes
#print axioms EditorLeanProofs.unchanged_without_original
#print axioms EditorLeanProofs.saveDocument_decomposition
#print axioms EditorLeanProofs.conflict_iff
#print axioms EditorLeanProofs.same_path_conflict_iff
#print axioms EditorLeanProofs.save_as_existing_conflicts
#print axioms EditorLeanProofs.deleted_file_conflicts
#print axioms EditorLeanProofs.new_file_allowed
#print axioms EditorLeanProofs.explicit_overwrite_allowed
#print axioms EditorLeanProofs.rejected_save_is_error
#print axioms EditorLeanProofs.changed_bom_encoding
#print axioms EditorLeanProofs.changed_no_bom_encoding
#print axioms EditorLeanProofs.changed_bom_prefix
#print axioms EditorLeanProofs.changed_bom_size
#print axioms EditorLeanProofs.utf8_roundtrip
#print axioms EditorLeanProofs.invalid_utf8_rejected
#print axioms EditorLeanProofs.absent_document_is_empty
#print axioms EditorLeanProofs.slice_length
#print axioms EditorLeanProofs.slice_bounded
#print axioms EditorLeanProofs.slice_no_growth
#print axioms EditorLeanProofs.slice_reversed_empty
