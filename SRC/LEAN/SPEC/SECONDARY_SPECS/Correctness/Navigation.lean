import CODE.LeanEdit

/-!
# Supporting specifications: Navigation

Character-slice invariants supporting safe internal text operations; these are not additional promises about GUI cursor behavior.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
A character slice has exactly the requested length or the remaining available length,
whichever is smaller.
-/
def slice_length : Prop :=
  ∀ (text : String) (first last : Nat),
    (charSlice text first last).length = min (last-first) (text.length-first)


/--SECONDARY SPEC
A slice never contains more characters than the requested interval permits.
-/
def slice_bounded : Prop :=
  ∀ (text : String) (first last : Nat),
    (charSlice text first last).length ≤ last-first


/--SECONDARY SPEC
A slice never contains more characters than the original text.
-/
def slice_no_growth : Prop :=
  ∀ (text : String) (first last : Nat),
    (charSlice text first last).length ≤ text.length


/--SECONDARY SPEC
A slice whose end is at or before its start is the empty string.
-/
def slice_reversed_empty : Prop :=
  ∀ (text : String) (first last : Nat) (_h : last ≤ first),
    charSlice text first last = ""

/--SECONDARY SPEC
When working out where to move by one word, the app chooses a position within the text
or at its end.
-/
def word_navigation_bounded : Prop :=
  ∀ (text : String) (offset : Nat) (forward : Bool),
    wordBoundary text offset forward ≤ text.length

/--SECONDARY SPEC
When working out a forward move by one word, the app chooses a position between the
starting point and the end of the text. A starting point beyond the text is treated as
its end.
-/
def word_forward_bounds : Prop :=
  ∀ (text : String) (offset : Nat),
    min offset text.length ≤ wordBoundary text offset true ∧
    wordBoundary text offset true ≤ text.length

/--SECONDARY SPEC
When working out a backward move by one word, the app never chooses a position to the
right of the starting point. A starting point beyond the text is treated as its end.
-/
def word_backward_bounds : Prop :=
  ∀ (text : String) (offset : Nat),
    wordBoundary text offset false ≤ min offset text.length

/--SECONDARY SPEC
Using an offset beyond the text gives the same result as starting at its end.
-/
def word_navigation_clamps : Prop :=
∀ (text : String) (offset : Nat) (forward : Bool),
    wordBoundary text offset forward =
      wordBoundary text (min offset text.length) forward

end LeanEditSpec
