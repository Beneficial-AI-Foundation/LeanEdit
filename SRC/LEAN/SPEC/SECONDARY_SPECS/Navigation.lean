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

end LeanEditSpec
