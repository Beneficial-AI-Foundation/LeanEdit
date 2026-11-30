import CODE.LeanEdit

/-!
# 7. Editing correctness: reversible indentation

These specifications protect text during indentation transformations. They concern the pure text functions, not every widget action or the native undo stack.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
Adding a positive number of leading spaces to every line and then removing that amount
restores the complete original text, including empty lines and trailing newlines.
-/
def indent_roundtrip : Prop :=
  ∀ (text : String) (n : Nat) (_hn : 0 < n),
    indentText (indentText text (n : Int)) (-(n : Int)) = text


/--PRIMARY SPEC
Indenting an entire document by zero leaves its text exactly unchanged.
-/
def indent_zero : Prop :=
  ∀ (text : String),
    indentText text 0 = text


end LeanEditSpec
