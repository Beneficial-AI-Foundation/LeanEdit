import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Correctness.Editing

/-!
# 7. Editing correctness: reversible indentation

These specifications protect text during indentation transformations. They concern the pure text functions, not every widget action or the native undo stack.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
Adding the same positive number of spaces to the start of every line, then removing
them, restores the entire original text, including blank lines and line breaks at the
end. Adding zero spaces changes nothing.
-/
def indentation_preserves_text : Prop :=
  indent_roundtrip ∧
  indent_zero

end LeanEditSpec
