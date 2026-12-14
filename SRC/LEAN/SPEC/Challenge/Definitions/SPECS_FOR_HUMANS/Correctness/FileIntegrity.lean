import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Correctness.FileIntegrity

/-!
# 1. File integrity: successful saves recover exact text and saved documents

These specifications connect the real save and open operations. Every successful save records recoverable bytes and exactly the requested text; opening those unchanged bytes restores the complete saved Document. They also preserve original loaded bytes and formatting. Successful, faithful filesystem operations and no intervening byte changes remain explicit assumptions.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
If Save succeeds, its result contains the exact requested text within the text-size
limit and recorded file contents that reconstruct it. Reopening the same final file
location with a correct read of those unchanged contents restores the full saved
document: text, file contents, location, format label and line-break settings. Cursor
position and Undo history are excluded.
-/
def save_and_reload_preserves_document : Prop :=
  successful_save_certificate ∧
  saved_file_unchanged_reload

/--PRIMARY SPEC
Once file contents have been successfully interpreted as a document, preparing it for
saving without edits reproduces those contents exactly. Interpreting the prepared
contents again at the same file location returns the same document. These steps do not
guarantee that actual file reads or writes succeed.
-/
def unedited_document_roundtrip : Prop :=
  loaded_unchanged_bytes ∧
  unchanged_reload_io

/--PRIMARY SPEC
When interpreting file contents as text, the app rejects anything that breaks the rules
of UTF-8, the standard text-file format it uses.
-/
def invalid_utf8_rejected : Prop :=
  ∀ (bytes : ByteArray) (_h : ¬ bytes.IsValidUTF8),
    String.fromUTF8? bytes = none

/--PRIMARY SPEC
When there is no input file, the document reader creates an empty document with the
requested file location.
-/
def absent_document_is_empty : Prop :=
  ∀ (path : String),
    decodeDocument path none = pure ({path} : Document)

end LeanEditSpec
