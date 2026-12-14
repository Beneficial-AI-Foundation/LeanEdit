import Challenge.Definitions.SPECS_FOR_HUMANS.Correctness.Editing

namespace LeanEditProofs

/-- Adding the same positive number of spaces to the start of every line, then removing them, restores the entire original text, including blank lines and line breaks at the end. Adding zero spaces changes nothing. -/
theorem indentation_preserves_text : LeanEditSpec.indentation_preserves_text := sorry

end LeanEditProofs
