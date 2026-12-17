import Challenge.Definitions.PRIMARY_SPECS.Correctness.Editing

namespace LeanEditProofs

/-- Positive indentation adds the requested number of spaces to every line, including empty lines and the empty line after a trailing line break. Removing that indentation restores the original text. Zero indentation leaves the text unchanged. -/
theorem indentation_preserves_text : LeanEditSpec.indentation_preserves_text := sorry

end LeanEditProofs
