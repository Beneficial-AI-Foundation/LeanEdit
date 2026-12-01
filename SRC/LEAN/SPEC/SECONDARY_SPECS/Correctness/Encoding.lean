import CODE.LeanEdit

/-!
# Supporting specifications: Encoding

Encoded-size bookkeeping for the BOM representation, supporting reasoning about byte budgets.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
Adding the UTF-8 BOM increases the encoded body size by exactly three bytes.
-/
def changed_bom_size : Prop :=
  ∀ (doc : Document) (text : String)
    (_htext : text ≠ doc.text) (_hbom : doc.bom = true),
    (encodeDocument doc text).size = 3 + (text.replace "\n" doc.newline).toUTF8.size

/--SECONDARY SPEC
With the optional file-format label on, edited text is prepared for saving in UTF-8 (a
standard text-file format), using the selected type of line break. The label at the
start identifies this format.
-/
def changed_bom_encoding : Prop :=
  ∀ (doc : Document) (text : String)
    (_htext : text ≠ doc.text) (_hbom : doc.bom = true),
    encodeDocument doc text =
      ByteArray.mk #[239,187,191] ++ (text.replace "\n" doc.newline).toUTF8

/--SECONDARY SPEC
With the optional file-format label off, edited text is prepared for saving in UTF-8 (a
standard text-file format), using the selected type of line break. No label is added.
-/
def changed_no_bom_encoding : Prop :=
  ∀ (doc : Document) (text : String)
    (_htext : text ≠ doc.text) (_hbom : doc.bom = false),
    encodeDocument doc text = (text.replace "\n" doc.newline).toUTF8

/--SECONDARY SPEC
With the optional file-format label on, the prepared file begins with exactly the
standard label for UTF-8 (a text-file format). The label takes three bytes of space;
bytes are the units used to measure file size.
-/
def changed_bom_prefix : Prop :=
  ∀ (doc : Document) (text : String)
    (_htext : text ≠ doc.text) (_hbom : doc.bom = true),
    (encodeDocument doc text).extract 0 3 = ByteArray.mk #[239,187,191]

end LeanEditSpec
