import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Correctness.Encoding

/-!
# 6. Edited-file encoding: honor BOM and newline settings

These specifications describe the bytes produced after an edit. They establish the chosen encoding formula, including the optional three-byte UTF-8 BOM; they do not claim that all arbitrary edited text survives newline normalization unchanged.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
When the text differs from the original, the encoder replaces LF with the document's
line-break setting, then encodes as UTF-8. The format-marker flag controls whether the
encoder prepends the three-byte UTF-8 marker. The text itself can also begin with those
bytes. Save preparation separately checks that decoding restores the requested text.
-/
def edited_file_format : Prop :=
  changed_bom_encoding ∧
  changed_no_bom_encoding ∧
  changed_bom_prefix

end LeanEditSpec
