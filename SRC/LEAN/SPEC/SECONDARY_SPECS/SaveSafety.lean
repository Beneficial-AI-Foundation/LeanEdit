import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Definitions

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


end LeanEditSpec
