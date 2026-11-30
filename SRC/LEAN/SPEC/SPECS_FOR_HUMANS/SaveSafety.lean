import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Definitions

/-!
# 2. Save safety: reject accidental overwrites

These specifications describe the conflict decision and the branch that refuses a save. They connect the stated policy to the real save function. Atomic filesystem behavior and concurrent writers remain outside these statements.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
A detected conflict makes the checked save body return its conflict error without
running the subsequent write.
-/
def rejected_save_is_error : Prop :=
  ∀ (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool)
    (_h : saveConflict doc path existing overwrite = true),
    checkedSave doc text path existing overwrite =
      (throw (IO.userError "CONFLICT: file changed on disk or destination already exists.") : IO Document)


/--PRIMARY SPEC
A save conflicts exactly when overwrite was not requested and the destination bytes
differ from what the document expects.
-/
def conflict_iff : Prop :=
  ∀ (doc : Document) (path : String)
    (existing : Option ByteArray) (overwrite : Bool),
    saveConflict doc path existing overwrite = true ↔
      overwrite = false ∧ existing ≠ expectedBytes doc path


/--PRIMARY SPEC
Saving back to the same path detects any difference between the current disk bytes and
the recorded original bytes.
-/
def same_path_conflict_iff : Prop :=
  ∀ (doc : Document) (existing : Option ByteArray),
    saveConflict doc doc.path existing false = true ↔ existing ≠ doc.original


/--PRIMARY SPEC
Saving under a different name refuses an already existing destination unless overwrite
is explicitly allowed.
-/
def save_as_existing_conflicts : Prop :=
  ∀ (doc : Document) (path : String) (raw : ByteArray)
    (_hpath : path ≠ doc.path),
    saveConflict doc path (some raw) false = true


/--PRIMARY SPEC
If the originally loaded file disappears, an ordinary save reports a conflict instead of
silently recreating it.
-/
def deleted_file_conflicts : Prop :=
  ∀ (doc : Document) (raw : ByteArray)
    (_horiginal : doc.original = some raw),
    saveConflict doc doc.path none false = true


/--PRIMARY SPEC
A new document may be saved at its own path when neither original bytes nor a
destination file exist.
-/
def new_file_allowed : Prop :=
  ∀ (doc : Document) (_horiginal : doc.original = none),
    saveConflict doc doc.path none false = false


/--PRIMARY SPEC
Explicit permission to overwrite disables the conflict check; separate resource and
filesystem checks may still reject the save.
-/
def explicit_overwrite_allowed : Prop :=
  ∀ (doc : Document) (path : String) (existing : Option ByteArray),
    saveConflict doc path existing true = false

end LeanEditSpec
