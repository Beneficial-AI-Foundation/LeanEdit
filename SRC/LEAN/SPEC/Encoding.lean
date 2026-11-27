import CODE.LeanEdit

/-!
# 6. Edited-file encoding: honor BOM and newline settings

These specifications describe the bytes produced after an edit. They establish the chosen encoding formula, including the optional three-byte UTF-8 BOM; they do not claim that all arbitrary edited text survives newline normalization unchanged.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
An edited document with BOM enabled encodes to the three BOM bytes followed by UTF-8
text using the selected newline replacement.
-/
def changed_bom_encoding : Prop :=
  ∀ (doc : Document) (text : String)
    (_htext : text ≠ doc.text) (_hbom : doc.bom = true),
    encodeDocument doc text =
      ByteArray.mk #[239,187,191] ++ (text.replace "\n" doc.newline).toUTF8

/--
An edited document with BOM disabled encodes exactly the newline-replaced text as UTF-8,
without adding a BOM.
-/
def changed_no_bom_encoding : Prop :=
  ∀ (doc : Document) (text : String)
    (_htext : text ≠ doc.text) (_hbom : doc.bom = false),
    encodeDocument doc text = (text.replace "\n" doc.newline).toUTF8

/--
The first three bytes of an edited BOM-enabled document are exactly the UTF-8 BOM
marker.
-/
def changed_bom_prefix : Prop :=
  ∀ (doc : Document) (text : String)
    (_htext : text ≠ doc.text) (_hbom : doc.bom = true),
    (encodeDocument doc text).extract 0 3 = ByteArray.mk #[239,187,191]

/--
Adding the UTF-8 BOM increases the encoded body size by exactly three bytes.
-/
def changed_bom_size : Prop :=
  ∀ (doc : Document) (text : String)
    (_htext : text ≠ doc.text) (_hbom : doc.bom = true),
    (encodeDocument doc text).size = 3 + (text.replace "\n" doc.newline).toUTF8.size

end LeanEditSpec
