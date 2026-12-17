import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Correctness.Editing

/-!
# 7. Editing correctness: reversible indentation

These specifications protect text during indentation transformations. They concern the pure text functions, not every widget action or the native undo stack.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
Positive indentation adds the requested number of spaces to every line, including
empty lines and the empty line after a trailing line break. Removing that indentation
restores the original text. Zero indentation leaves the text unchanged.
-/
def indentation_preserves_text : Prop :=
  indent_roundtrip ∧
  indent_zero ∧
  indent_text_positive

end LeanEditSpec
