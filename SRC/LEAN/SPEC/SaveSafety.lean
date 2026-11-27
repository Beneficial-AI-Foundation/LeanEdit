import CODE.LeanEdit

/-!
# 2. Save safety: reject accidental overwrites

These specifications describe the conflict decision and the branch that refuses a save. They connect the stated policy to the real save function. Atomic filesystem behavior and concurrent writers remain outside these statements.
-/

namespace LeanEditSpec

/--
The bytes a destination is expected to contain: the recorded original for the same path,
or no file for Save As.
-/
def expectedBytes (doc : Document) (path : String) : Option ByteArray :=
  if path == doc.path then doc.original else none

/--
The specification-level conflict predicate: refuse a mismatch unless overwrite is
explicit.
-/
def saveConflict (doc : Document) (path : String)
    (existing : Option ByteArray) (overwrite : Bool) : Bool :=
  !overwrite && existing != expectedBytes doc path

/--
Names the existing post-read save body for specification purposes. The decomposition
specification connects it to the real implementation; the application does not import
this definition.
-/
def checkedSave (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool) : IO Document := do
  if saveConflict doc path existing overwrite then
    throw <| IO.userError "CONFLICT: file changed on disk or destination already exists."
  withBudget text.utf8ByteSize maxTextBytes (pure ())
  let bytes := encodeDocument doc text
  atomicWrite path bytes
  return {doc with path,text,original:=some bytes}

/--
The real save operation first resolves the path and reads existing bytes, then runs
exactly the checked save body described here.
-/
def saveDocument_decomposition : Prop :=
  ∀ (doc : Document) (text path : String) (overwrite : Bool),
    saveDocument doc text path overwrite = (do
      let path ← canonical path
      let existing ← readOptional path
      checkedSave doc text path existing overwrite)

/--
A detected conflict makes the checked save body return its conflict error without
running the subsequent write.
-/
def rejected_save_is_error : Prop :=
  ∀ (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool)
    (_h : saveConflict doc path existing overwrite = true),
    checkedSave doc text path existing overwrite =
      (throw (IO.userError "CONFLICT: file changed on disk or destination already exists.") : IO Document)

/--
A save conflicts exactly when overwrite was not requested and the destination bytes
differ from what the document expects.
-/
def conflict_iff : Prop :=
  ∀ (doc : Document) (path : String)
    (existing : Option ByteArray) (overwrite : Bool),
    saveConflict doc path existing overwrite = true ↔
      overwrite = false ∧ existing ≠ expectedBytes doc path

/--
Saving back to the same path detects any difference between the current disk bytes and
the recorded original bytes.
-/
def same_path_conflict_iff : Prop :=
  ∀ (doc : Document) (existing : Option ByteArray),
    saveConflict doc doc.path existing false = true ↔ existing ≠ doc.original

/--
Saving under a different name refuses an already existing destination unless overwrite
is explicitly allowed.
-/
def save_as_existing_conflicts : Prop :=
  ∀ (doc : Document) (path : String) (raw : ByteArray)
    (_hpath : path ≠ doc.path),
    saveConflict doc path (some raw) false = true

/--
If the originally loaded file disappears, an ordinary save reports a conflict instead of
silently recreating it.
-/
def deleted_file_conflicts : Prop :=
  ∀ (doc : Document) (raw : ByteArray)
    (_horiginal : doc.original = some raw),
    saveConflict doc doc.path none false = true

/--
A new document may be saved at its own path when neither original bytes nor a
destination file exist.
-/
def new_file_allowed : Prop :=
  ∀ (doc : Document) (_horiginal : doc.original = none),
    saveConflict doc doc.path none false = false

/--
Explicit permission to overwrite disables the conflict check; separate resource and
filesystem checks may still reject the save.
-/
def explicit_overwrite_allowed : Prop :=
  ∀ (doc : Document) (path : String) (existing : Option ByteArray),
    saveConflict doc path existing true = false

end LeanEditSpec
