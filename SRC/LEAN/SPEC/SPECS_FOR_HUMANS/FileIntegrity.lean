import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Definitions

/-!
# 1. File integrity: successful saves recover exact text and saved documents

These specifications connect the real save and open operations. Every successful save records recoverable bytes and exactly the requested text; opening those unchanged bytes restores the complete saved Document. They also preserve original loaded bytes and formatting. Successful, faithful filesystem operations and no intervening byte changes remain explicit assumptions.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
After a file is successfully decoded, encoding it without edits gives back exactly the
bytes that were loaded.
-/
def loaded_unchanged_bytes : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    encodeDocument doc doc.text = raw


/--PRIMARY SPEC
The same unchanged-document recovery reaches the actual IO decoder wrapper; this does
not assert that operating-system reads or writes succeed.
-/
def unchanged_reload_io : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    decodeDocument path (some (encodeDocument doc doc.text)) = pure doc


/--PRIMARY SPEC
The UTF-8 decoder rejects every invalid byte sequence instead of silently accepting
corrupt text.
-/
def invalid_utf8_rejected : Prop :=
  ∀ (bytes : ByteArray) (_h : ¬ bytes.IsValidUTF8),
    String.fromUTF8? bytes = none


/--PRIMARY SPEC
When there is no input file, the decoder creates an empty document with the requested
path.
-/
def absent_document_is_empty : Prop :=
  ∀ (path : String),
    decodeDocument path none = pure ({path} : Document)


/--PRIMARY SPEC
Every successful execution of saveDocument returns a document whose exact text fits the
budget and whose recorded bytes decode back to that complete document. This is a
postcondition of the real save entry point, not just a separate codec model.
-/
def successful_save_certificate : Prop :=
  ∀ (doc : Document) (text path : String) (overwrite : Bool) (saved : Document), IOCompletes (saveDocument doc text path overwrite) saved → ∃ bytes, saved.original = some bytes ∧ decodeDocumentData saved.path (some bytes) = .ok saved ∧ saved.text = text ∧ saved.text.utf8ByteSize ≤ maxTextBytes


/--PRIMARY SPEC
If an actual save succeeds and a later open resolves to the saved path and reads the
same saved bytes, the real openDocument operation returns the entire saved document
exactly, including its text, bytes, path, BOM and newline metadata. Native IO must
faithfully report those unchanged bytes; cursor positions and undo history are not part
of Document.
-/
def saved_file_unchanged_reload : Prop :=
  ∀ (doc : Document) (text path : String) (overwrite : Bool) (saved : Document)
    (bytes : ByteArray) (before resolved read : Void IO.RealWorld),
    IOCompletes (saveDocument doc text path overwrite) saved →
    saved.original = some bytes →
    canonical saved.path before = .ok saved.path resolved →
    readOptional saved.path resolved = .ok (some bytes) read →
    openDocument saved.path before = .ok saved read

end LeanEditSpec
