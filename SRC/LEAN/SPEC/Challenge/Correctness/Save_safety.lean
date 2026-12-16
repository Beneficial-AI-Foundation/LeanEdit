import Challenge.Definitions.SPECS_FOR_HUMANS.Correctness.SaveSafety

namespace LeanEditProofs

/-- Without replacement permission, the save check requires the recorded original contents at the document's own file location, or no file at a different location. Changed or missing originals and existing Save As destinations cause a conflict. A detected conflict stops the checked save step before writing. This checks the supplied file contents; it does not cover changes another program makes after the check. -/
theorem save_conflict_protection : LeanEditSpec.save_conflict_protection := sorry

/-- For a new document with no recorded original file, an unused destination at its own file location passes the conflict check. Explicit replacement permission bypasses that check at any destination. Neither result guarantees a successful save: size limits and file-access checks may still fail. -/
theorem save_conflict_admission : LeanEditSpec.save_conflict_admission := sorry

end LeanEditProofs
