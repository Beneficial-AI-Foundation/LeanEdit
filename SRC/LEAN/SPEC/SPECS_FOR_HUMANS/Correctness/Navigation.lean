import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Correctness.Navigation

/-!
# 8. Navigation safety: stay within the text

These specifications bound slices and word-navigation offsets. They establish size and direction properties, not a complete linguistic definition of a word or every GUI cursor behavior.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
Word navigation counts characters. It treats a starting offset beyond the text as its
end. The result lies between the effective starting point and the end for forward
moves, or between the beginning and the effective starting point for backward moves.
Both endpoints are allowed.
-/
def word_navigation_safety : Prop :=
  word_navigation_bounded ∧
  word_forward_bounds ∧
  word_backward_bounds ∧
  word_navigation_clamps

end LeanEditSpec
