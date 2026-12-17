import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Correctness.FileIntegrity

/-!
# 1. File integrity: successful saves recover exact text and saved documents

These specifications connect the real save and open operations. Every successful save records recoverable bytes and exactly the requested text; opening those unchanged bytes restores the complete saved Document. They also preserve original loaded bytes and formatting. Successful, faithful filesystem operations and no intervening byte changes remain explicit assumptions.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
Save preparation uses the document encoder and succeeds exactly when the encoded bytes
decode to the requested text. If Save succeeds, its result records recoverable
contents and the exact requested text within the text-size limit. Reopening the same
resolved location and reading its unchanged bytes restores the saved document's text,
bytes, path, format marker and line-break settings.
-/
def save_and_reload_preserves_document : Prop :=
  successful_save_certificate ∧
  saved_file_unchanged_reload ∧
  prepare_save_ok_iff

/--PRIMARY SPEC
Given a successfully decoded document, preparing to save it without edits at the same
location returns the exact original bytes and the same document. Decoding those bytes
again at that location also returns the same document.
-/
def unedited_document_roundtrip : Prop :=
  loaded_unchanged_bytes ∧
  unchanged_reload_io ∧
  unedited_prepare_exact

/--PRIMARY SPEC
When opening a file, the app rejects contents that break the rules of UTF-8, the
standard text-file format it uses, whether or not they start with the optional format
label. It reports "This file is not valid UTF-8. Nothing was changed." and creates no
document. This assumes the file's contents were read correctly.
-/
def invalid_utf8_rejected : Prop :=
  ∀ (path : String) (bytes : ByteArray) (_h : ¬ bytes.IsValidUTF8),
    decodeDocument path (some bytes) =
      throw (IO.userError "This file is not valid UTF-8. Nothing was changed.")

/--PRIMARY SPEC
When given file bytes, the document decoder first removes one leading UTF-8 marker
(BOM), if present. It succeeds exactly when the remaining bytes are valid UTF-8.
-/
def document_utf8_decoding : Prop :=
  document_utf8_validity ∧
  library_invalid_utf8_rejected

/--PRIMARY SPEC
When the document decoder receives no byte array, it returns an empty document at the
supplied file location. Opening from disk also requires the path, read and size checks
to succeed.
-/
def absent_document_is_empty : Prop :=
  ∀ (path : String),
    decodeDocument path none = pure ({path} : Document)

end LeanEditSpec
