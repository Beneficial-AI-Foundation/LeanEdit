import Challenge.Definitions.PRIMARY_SPECS.Correctness.Encoding

namespace LeanEditProofs

/-- When the text differs from the original, the encoder replaces LF with the document's line-break setting, then encodes as UTF-8. The format-marker flag controls whether the encoder prepends the three-byte UTF-8 marker. The text itself can also begin with those bytes. Save preparation separately checks that decoding restores the requested text. -/
theorem edited_file_format : LeanEditSpec.edited_file_format := sorry

end LeanEditProofs
