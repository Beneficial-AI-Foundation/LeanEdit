import CODE.LeanEdit

/-!
# 8. Navigation safety: stay within the text

These specifications bound slices and word-navigation offsets. They establish size and direction properties, not a complete linguistic definition of a word or every GUI cursor behavior.
-/

namespace LeanEditSpec

/--
Word navigation in either direction always returns an offset at or before the end of the
text.
-/
def word_navigation_bounded : Prop :=
  ∀ (text : String) (offset : Nat) (forward : Bool),
    wordBoundary text offset forward ≤ text.length

/--
Forward word navigation stays between the clamped starting offset and the end of the
text.
-/
def word_forward_bounds : Prop :=
  ∀ (text : String) (offset : Nat),
    min offset text.length ≤ wordBoundary text offset true ∧
    wordBoundary text offset true ≤ text.length

/--
Backward word navigation never moves to the right of the clamped starting offset.
-/
def word_backward_bounds : Prop :=
  ∀ (text : String) (offset : Nat),
    wordBoundary text offset false ≤ min offset text.length

/--
A character slice has exactly the requested length or the remaining available length,
whichever is smaller.
-/
def slice_length : Prop :=
  ∀ (text : String) (first last : Nat),
    (charSlice text first last).length = min (last-first) (text.length-first)

/--
A slice never contains more characters than the requested interval permits.
-/
def slice_bounded : Prop :=
  ∀ (text : String) (first last : Nat),
    (charSlice text first last).length ≤ last-first

/--
A slice never contains more characters than the original text.
-/
def slice_no_growth : Prop :=
  ∀ (text : String) (first last : Nat),
    (charSlice text first last).length ≤ text.length

/--
A slice whose end is at or before its start is the empty string.
-/
def slice_reversed_empty : Prop :=
  ∀ (text : String) (first last : Nat) (_h : last ≤ first),
    charSlice text first last = ""

end LeanEditSpec
