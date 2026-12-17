import Challenge.Definitions.PRIMARY_SPECS.Correctness.FileIntegrity

namespace LeanEditProofs

/-- Save preparation uses the document encoder and succeeds exactly when the encoded bytes decode to the requested text. If Save succeeds, its result records recoverable contents and the exact requested text within the text-size limit. Reopening the same resolved location and reading its unchanged bytes restores the saved document's text, bytes, path, format marker and line-break settings. -/
theorem save_and_reload_preserves_document : LeanEditSpec.save_and_reload_preserves_document := sorry

/-- Given a successfully decoded document, preparing to save it without edits at the same location returns the exact original bytes and the same document. Decoding those bytes again at that location also returns the same document. -/
theorem unedited_document_roundtrip : LeanEditSpec.unedited_document_roundtrip := sorry

/-- When opening a file, the app rejects contents that break the rules of UTF-8, the standard text-file format it uses, whether or not they start with the optional format label. It reports "This file is not valid UTF-8. Nothing was changed." and creates no document. This assumes the file's contents were read correctly. -/
theorem invalid_utf8_rejected : LeanEditSpec.invalid_utf8_rejected := sorry

/-- When given file bytes, the document decoder first removes one leading UTF-8 marker (BOM), if present. It succeeds exactly when the remaining bytes are valid UTF-8. -/
theorem document_utf8_decoding : LeanEditSpec.document_utf8_decoding := sorry

/-- When the document decoder receives no byte array, it returns an empty document at the supplied file location. Opening from disk also requires the path, read and size checks to succeed. -/
theorem absent_document_is_empty : LeanEditSpec.absent_document_is_empty := sorry

end LeanEditProofs
