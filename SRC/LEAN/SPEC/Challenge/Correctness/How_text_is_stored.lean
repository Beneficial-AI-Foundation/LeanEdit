import Challenge.Definitions.SPECS_FOR_HUMANS.Correctness.Encoding

namespace LeanEditProofs

/-- After an edit, text is prepared for saving in UTF-8 (a standard text-file format), using the document's selected type of line break. If the optional format label is on, exactly the standard three-byte label comes first; if off, no label is added. A byte is a unit of file size. -/
theorem edited_file_format : LeanEditSpec.edited_file_format := sorry

end LeanEditProofs
