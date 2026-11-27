import CODE.LeanEdit

/-!
# 7. Editing correctness: reversible indentation

These specifications protect text during indentation transformations. They concern the pure text functions, not every widget action or the native undo stack.
-/

namespace LeanEditSpec

/--
Adding a positive number of leading spaces to every line and then removing that amount
restores the complete original text, including empty lines and trailing newlines.
-/
def indent_roundtrip : Prop :=
  ∀ (text : String) (n : Nat) (_hn : 0 < n),
    indentText (indentText text (n : Int)) (-(n : Int)) = text

/--
Indenting an entire document by zero leaves its text exactly unchanged.
-/
def indent_zero : Prop :=
  ∀ (text : String),
    indentText text 0 = text

/--
Adding a positive number of spaces to a single line and then removing that amount
restores the original line, including existing tabs or spaces.
-/
def indent_line_roundtrip : Prop :=
  ∀ (line : String) (n : Nat) (_hn : 0 < n),
    indentLine (indentLine line ((n : Int))) (-(n : Int)) = line

/--
Indenting a single line by zero leaves it exactly unchanged.
-/
def indent_line_zero : Prop :=
  ∀ (line : String),
    indentLine line 0 = line

end LeanEditSpec
