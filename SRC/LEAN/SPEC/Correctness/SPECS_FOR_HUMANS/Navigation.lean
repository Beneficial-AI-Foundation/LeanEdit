import CODE.LeanEdit
import SPEC.Correctness.SECONDARY_SPECS.Navigation

/-!
# 8. Navigation safety: stay within the text

These specifications bound slices and word-navigation offsets. They establish size and direction properties, not a complete linguistic definition of a word or every GUI cursor behavior.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
When calculating a word move, the result stays within the text: forward results are
between the starting point and the end; backward results are between the beginning and
the starting point. Endpoints are allowed. A starting point beyond the text is treated
as the end. This proves where the result can lie and its direction, not correct
recognition of words or actual on-screen movement.
-/
def word_navigation_safety : Prop :=
  word_navigation_bounded ∧
  word_forward_bounds ∧
  word_backward_bounds

end LeanEditSpec
