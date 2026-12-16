import Challenge.Definitions.PRIMARY_SPECS.Correctness.FileIntegrity

namespace LeanEditProofs

/-- If Save succeeds, its result contains the exact requested text within the text-size limit and recorded file contents that reconstruct it. Reopening the same final file location with a correct read of those unchanged contents restores the full saved document: text, file contents, location, format label and line-break settings. Cursor position and Undo history are excluded. -/
theorem save_and_reload_preserves_document : LeanEditSpec.save_and_reload_preserves_document := sorry

/-- Once file contents have been successfully interpreted as a document, preparing it for saving without edits reproduces those contents exactly. Interpreting the prepared contents again at the same file location returns the same document. These steps do not guarantee that actual file reads or writes succeed. -/
theorem unedited_document_roundtrip : LeanEditSpec.unedited_document_roundtrip := sorry

/-- When opening a file, the app rejects contents that break the rules of UTF-8, the standard text-file format it uses, whether or not they start with the optional format label. It reports "This file is not valid UTF-8. Nothing was changed." and creates no document. This assumes the file's contents were read correctly. -/
theorem invalid_utf8_rejected : LeanEditSpec.invalid_utf8_rejected := sorry

/-- When there is no input file, the document reader creates an empty document with the requested file location. -/
theorem absent_document_is_empty : LeanEditSpec.absent_document_is_empty := sorry

end LeanEditProofs
