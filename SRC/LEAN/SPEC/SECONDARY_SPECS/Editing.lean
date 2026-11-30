import CODE.LeanEdit

/-!
# Supporting specifications: Editing

Single-line indentation lemmas supporting the whole-document indentation promises.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
Adding a positive number of spaces to a single line and then removing that amount
restores the original line, including existing tabs or spaces.
-/
def indent_line_roundtrip : Prop :=
  ∀ (line : String) (n : Nat) (_hn : 0 < n),
    indentLine (indentLine line ((n : Int))) (-(n : Int)) = line


/--SECONDARY SPEC
Indenting a single line by zero leaves it exactly unchanged.
-/
def indent_line_zero : Prop :=
  ∀ (line : String),
    indentLine line 0 = line

end LeanEditSpec
