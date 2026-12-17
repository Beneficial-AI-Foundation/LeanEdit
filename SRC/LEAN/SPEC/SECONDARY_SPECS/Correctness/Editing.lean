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

/--SECONDARY SPEC
Adding the same number of spaces (one or more) at the start of every line, then removing
them, restores the original text, including blank lines and line breaks at the end.
-/
def indent_roundtrip : Prop :=
  ∀ (text : String) (n : Nat) (_hn : 0 < n),
    indentText (indentText text (n : Int)) (-(n : Int)) = text

/--SECONDARY SPEC
Asking to add zero spaces at the start of each line leaves the text unchanged.
-/
def indent_zero : Prop :=
  ∀ (text : String),
    indentText text 0 = text

/--SECONDARY SPEC
A positive indentation prefixes every split line with the requested number of spaces.
-/
def indent_text_positive : Prop :=
∀ (text : String) (n : Nat), 0 < n →
    indentText text (n : Int) =
      join (((text.split '\n').toList.map (·.copy)).map (fun line ↦ spaces n ++ line))

end LeanEditSpec
