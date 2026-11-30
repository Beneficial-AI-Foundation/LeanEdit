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

end LeanEditSpec
