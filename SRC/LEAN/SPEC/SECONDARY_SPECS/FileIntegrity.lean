import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Definitions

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


end LeanEditSpec
