import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Correctness.Definitions

/-!
# Supporting specifications: FileIntegrity

Decoder bookkeeping and intermediate save certificates used to connect exact text and byte recovery to actual IO operations.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
Encoding an unchanged loaded document and decoding those bytes at the same path recovers
the entire decoded document.
-/
def unchanged_reload : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    decodeDocumentData path (some (encodeDocument doc doc.text)) = .ok doc


/--SECONDARY SPEC
Every successfully decoded file remembers its exact original bytes, so later unchanged
saves can preserve them.
-/
def decode_records_original : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    doc.original = some raw


/--SECONDARY SPEC
When the pure decoder succeeds, the IO decoder returns that same document without
replacing it with a different value.
-/
def successful_decode_io : Prop :=
  ∀ (path : String) (raw : Option ByteArray) (doc : Document)
    (_h : decodeDocumentData path raw = .ok doc),
    decodeDocument path raw = pure doc


/--SECONDARY SPEC
A document with recorded original bytes encodes unchanged to those exact bytes,
regardless of its formatting settings.
-/
def unchanged_bytes : Prop :=
  ∀ (doc : Document) (raw : ByteArray)
    (_h : doc.original = some raw),
    encodeDocument doc doc.text = raw


/--SECONDARY SPEC
An unchanged document that has no recorded original file encodes as the UTF-8 bytes of
its text.
-/
def unchanged_without_original : Prop :=
  ∀ (doc : Document)
    (_h : doc.original = none),
    encodeDocument doc doc.text = doc.text.toUTF8


/--SECONDARY SPEC
Turning any Lean string into UTF-8 bytes and decoding those bytes recovers the same
string.
-/
def utf8_roundtrip : Prop :=
  ∀ (text : String),
    String.fromUTF8? text.toUTF8 = some text


/--SECONDARY SPEC
Every accepted save image decodes to its complete saved document, even after edits or
Save As. The check is performed before any write.
-/
def prepared_save_reloads : Prop :=
  ∀ (doc : Document) (text path : String) (bytes : ByteArray) (saved : Document), prepareSave doc text path = .ok (bytes, saved) → decodeDocumentData path (some bytes) = .ok saved


/--SECONDARY SPEC
Every accepted save image preserves the exact text supplied by the editor. An encoding
that would lose text is rejected instead of silently changing it.
-/
def prepared_save_preserves_text : Prop :=
  ∀ (doc : Document) (text path : String) (bytes : ByteArray) (saved : Document), prepareSave doc text path = .ok (bytes, saved) → saved.text = text


/--SECONDARY SPEC
The accepted saved document records precisely the bytes being passed to the writer,
which connects the later unchanged-file assumption to the actual save payload.
-/
def prepared_save_remembers_bytes : Prop :=
  ∀ (doc : Document) (text path : String) (bytes : ByteArray) (saved : Document), prepareSave doc text path = .ok (bytes, saved) → saved.original = some bytes


/--SECONDARY SPEC
A successful decode records exactly the path supplied to the decoder.
-/
def decoded_document_path : Prop :=
  ∀ (path : String) (bytes : ByteArray) (doc : Document), decodeDocumentData path (some bytes) = .ok doc → doc.path = path


/--SECONDARY SPEC
Whenever the actual lossless-save body successfully returns, its result contains the
exact input text and a complete document recoverable from its written bytes. The writer
may change the world; no effect-free-write assumption is made.
-/
def lossless_writer_result : Prop :=
  ∀ (writer : String → ByteArray → IO Unit) (doc : Document) (text path : String) (saved : Document), IOCompletes (saveLosslessWith writer doc text path) saved → ∃ bytes, saved.original = some bytes ∧ decodeDocumentData path (some bytes) = .ok saved ∧ saved.text = text ∧ saved.path = path


/--SECONDARY SPEC
Once the app has successfully interpreted a file's contents as a document, preparing it
for saving without edits reproduces the original file contents exactly.
-/
def loaded_unchanged_bytes : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    encodeDocument doc doc.text = raw

/--SECONDARY SPEC
Once the app has successfully interpreted a file, preparing that document for saving and
interpreting the prepared contents again without edits restores the same document. These
steps are guaranteed; reading or writing the actual file may still fail.
-/
def unchanged_reload_io : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    decodeDocument path (some (encodeDocument doc doc.text)) = pure doc

/--SECONDARY SPEC
After Save succeeds, the resulting document contains the exact text you asked to save,
within its size limit, together with the file contents needed to restore the complete
saved document.
-/
def successful_save_certificate : Prop :=
  ∀ (doc : Document) (text path : String) (overwrite : Bool) (saved : Document), IOCompletes (saveDocument doc text path overwrite) saved → ∃ bytes, saved.original = some bytes ∧ decodeDocumentData saved.path (some bytes) = .ok saved ∧ saved.text = text ∧ saved.text.utf8ByteSize ≤ maxTextBytes

/--SECONDARY SPEC
If Save succeeds and the computer later correctly reads the unchanged file at the same
location, opening it restores the saved document exactly. This includes its text, file
contents, location, optional format label and line-break settings, but not cursor
position or Undo history.
-/
def saved_file_unchanged_reload : Prop :=
  ∀ (doc : Document) (text path : String) (overwrite : Bool) (saved : Document)
    (bytes : ByteArray) (before resolved read : Void IO.RealWorld),
    IOCompletes (saveDocument doc text path overwrite) saved →
    saved.original = some bytes →
    canonical saved.path before = .ok saved.path resolved →
    readOptional saved.path resolved = .ok (some bytes) read →
    openDocument saved.path before = .ok saved read

/--SECONDARY SPEC
Save preparation succeeds exactly for the encoding that decodes back to the requested text.
-/
def prepare_save_ok_iff : Prop :=
∀ (doc : Document) (text path : String) (bytes : ByteArray) (saved : Document),
    prepareSave doc text path = .ok (bytes, saved) ↔
      bytes = encodeDocument doc text ∧
      decodeDocumentData path (some bytes) = .ok saved ∧ saved.text = text

/--SECONDARY SPEC
Save preparation for a decoded document without edits returns its exact bytes and document.
-/
def unedited_prepare_exact : Prop :=
∀ (path : String) (raw : ByteArray) (doc : Document),
    decodeDocumentData path (some raw) = .ok doc →
    prepareSave doc doc.text path = .ok (raw, doc)

/--SECONDARY SPEC
The standard-library UTF-8 conversion returns no string for invalid UTF-8 bytes.
-/
def library_invalid_utf8_rejected : Prop :=
  ∀ (bytes : ByteArray) (_h : ¬ bytes.IsValidUTF8),
    String.fromUTF8? bytes = none

/--SECONDARY SPEC
The document decoder accepts exactly valid UTF-8 after removing one optional leading BOM.
-/
def document_utf8_validity : Prop :=
∀ (path : String) (raw : ByteArray),
    (∃ doc, decodeDocumentData path (some raw) = .ok doc) ↔
      (if raw.size ≥ 3 && raw[0]! == 239 && raw[1]! == 187 && raw[2]! == 191
        then raw.extract 3 raw.size else raw).IsValidUTF8

end LeanEditSpec
