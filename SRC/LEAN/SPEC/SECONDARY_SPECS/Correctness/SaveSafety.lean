import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Correctness.Definitions

/-!
# Supporting specifications: SaveSafety

The structural connection between the real save entry point and its post-read body. The shared save-policy vocabulary is in Definitions.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
The real save operation first resolves the path and reads existing bytes, then runs
exactly the checked save body described here.
-/
def saveDocument_decomposition : Prop :=
  ∀ (doc : Document) (text path : String) (overwrite : Bool),
    saveDocument doc text path overwrite = (do
      let path ← canonical path
      let existing ← readOptional path
      checkedSave doc text path existing overwrite)


/--SECONDARY SPEC
If the save check detects a conflict (unexpected file contents, or a file unexpectedly
missing or already present), it reports an error before writing anything.
-/
def rejected_save_is_error : Prop :=
  ∀ (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool)
    (_h : saveConflict doc path existing overwrite = true),
    checkedSave doc text path existing overwrite =
      (throw (IO.userError "CONFLICT: file changed on disk or destination already exists.") : IO Document)

/--SECONDARY SPEC
Unless you allow replacement, the conflict check passes exactly when the destination is
as expected: unchanged contents at the original location, or no file at a new location.
-/
def conflict_iff : Prop :=
  ∀ (doc : Document) (path : String)
    (existing : Option ByteArray) (overwrite : Bool),
    saveConflict doc path existing overwrite = true ↔
      overwrite = false ∧ existing ≠ expectedBytes doc path

/--SECONDARY SPEC
When saving to the original location without permission to replace it, the check reports
a conflict exactly when the contents it checks differ from the recorded original.
-/
def same_path_conflict_iff : Prop :=
  ∀ (doc : Document) (existing : Option ByteArray),
    saveConflict doc doc.path existing false = true ↔ existing ≠ doc.original

/--SECONDARY SPEC
Save As reports a conflict if a file already exists at the new location, unless you
explicitly allow it to be replaced.
-/
def save_as_existing_conflicts : Prop :=
  ∀ (doc : Document) (path : String) (raw : ByteArray)
    (_hpath : path ≠ doc.path),
    saveConflict doc path (some raw) false = true

/--SECONDARY SPEC
If a file you opened has disappeared, saving to its original location reports a conflict
instead of silently recreating it, unless you have allowed replacement.
-/
def deleted_file_conflicts : Prop :=
  ∀ (doc : Document) (raw : ByteArray)
    (_horiginal : doc.original = some raw),
    saveConflict doc doc.path none false = true

/--SECONDARY SPEC
A new document with no original file passes the conflict check at its chosen location if
no file already exists there. Other checks can still stop the save.
-/
def new_file_allowed : Prop :=
  ∀ (doc : Document) (_horiginal : doc.original = none),
    saveConflict doc doc.path none false = false

/--SECONDARY SPEC
Allowing replacement skips the conflict check. A size limit or a problem accessing the
file can still stop the save.
-/
def explicit_overwrite_allowed : Prop :=
  ∀ (doc : Document) (path : String) (existing : Option ByteArray),
    saveConflict doc path existing true = false

end LeanEditSpec
