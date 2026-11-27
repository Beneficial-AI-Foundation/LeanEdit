import CODE.LeanEdit

/-!
# 8. Navigation safety: stay within the text

These specifications bound slices and word-navigation offsets. They establish size and direction properties, not a complete linguistic definition of a word or every GUI cursor behavior.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
Word navigation in either direction always returns an offset at or before the end of the
text.
-/
def word_navigation_bounded : Prop :=
  ∀ (text : String) (offset : Nat) (forward : Bool),
    wordBoundary text offset forward ≤ text.length


/--PRIMARY SPEC
Forward word navigation stays between the clamped starting offset and the end of the
text.
-/
def word_forward_bounds : Prop :=
  ∀ (text : String) (offset : Nat),
    min offset text.length ≤ wordBoundary text offset true ∧
    wordBoundary text offset true ≤ text.length


/--PRIMARY SPEC
Backward word navigation never moves to the right of the clamped starting offset.
-/
def word_backward_bounds : Prop :=
  ∀ (text : String) (offset : Nat),
    wordBoundary text offset false ≤ min offset text.length


end LeanEditSpec
