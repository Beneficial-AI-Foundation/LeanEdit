import CODE.LeanEdit
import SPEC.Correctness.SECONDARY_SPECS.SaveSafety

/-!
# 2. Save safety: reject accidental overwrites

These specifications describe the conflict decision and the branch that refuses a save. They connect the stated policy to the real save function. Atomic filesystem behavior and concurrent writers remain outside these statements.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
Without replacement permission, the save check requires the recorded original contents
at the document's own file location, or no file at a different location. Changed or
missing originals and existing Save As destinations cause a conflict. A detected
conflict stops the checked save step before writing. This checks the supplied file
contents; it does not cover changes another program makes after the check.
-/
def save_conflict_protection : Prop :=
  rejected_save_is_error ∧
  conflict_iff ∧
  same_path_conflict_iff ∧
  save_as_existing_conflicts ∧
  deleted_file_conflicts

/--PRIMARY SPEC
For a new document with no recorded original file, an unused destination at its own file
location passes the conflict check. Explicit replacement permission bypasses that check
at any destination. Neither result guarantees a successful save: size limits and
file-access checks may still fail.
-/
def save_conflict_admission : Prop :=
  new_file_allowed ∧
  explicit_overwrite_allowed

end LeanEditSpec
