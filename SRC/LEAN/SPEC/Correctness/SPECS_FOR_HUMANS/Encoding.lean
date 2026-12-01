import CODE.LeanEdit
import SPEC.Correctness.SECONDARY_SPECS.Encoding

/-!
# 6. Edited-file encoding: honor BOM and newline settings

These specifications describe the bytes produced after an edit. They establish the chosen encoding formula, including the optional three-byte UTF-8 BOM; they do not claim that all arbitrary edited text survives newline normalization unchanged.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
After an edit, text is prepared for saving in UTF-8 (a standard text-file format), using
the document's selected type of line break. If the optional format label is on, exactly
the standard three-byte label comes first; if off, no label is added. A byte is a unit
of file size.
-/
def edited_file_format : Prop :=
  changed_bom_encoding ∧
  changed_no_bom_encoding ∧
  changed_bom_prefix

end LeanEditSpec
