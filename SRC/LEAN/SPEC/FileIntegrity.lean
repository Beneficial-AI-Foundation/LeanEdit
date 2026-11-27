import CODE.LeanEdit

/-!
# 1. File integrity: successful saves recover exact text and saved documents

These specifications connect the real save and open operations. Every successful save records recoverable bytes and exactly the requested text; opening those unchanged bytes restores the complete saved Document. They also preserve original loaded bytes and formatting. Successful, faithful filesystem operations and no intervening byte changes remain explicit assumptions.
-/

namespace LeanEditSpec

/-- A successful execution of an actual IO computation, allowing its world token to
change. This observes a return value; it does not assume writes are effect-free. -/
def IOCompletes {α : Type} (action : IO α) (value : α) : Prop :=
  ∃ (before after : Void IO.RealWorld), action before = .ok value after

/--
After a file is successfully decoded, encoding it without edits gives back exactly the
bytes that were loaded.
-/
def loaded_unchanged_bytes : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    encodeDocument doc doc.text = raw

/--
Encoding an unchanged loaded document and decoding those bytes at the same path recovers
the entire decoded document.
-/
def unchanged_reload : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    decodeDocumentData path (some (encodeDocument doc doc.text)) = .ok doc

/--
The same unchanged-document recovery reaches the actual IO decoder wrapper; this does
not assert that operating-system reads or writes succeed.
-/
def unchanged_reload_io : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    decodeDocument path (some (encodeDocument doc doc.text)) = pure doc

/--
Every successfully decoded file remembers its exact original bytes, so later unchanged
saves can preserve them.
-/
def decode_records_original : Prop :=
  ∀ (path : String) (raw : ByteArray) (doc : Document)
    (_h : decodeDocumentData path (some raw) = .ok doc),
    doc.original = some raw

/--
When the pure decoder succeeds, the IO decoder returns that same document without
replacing it with a different value.
-/
def successful_decode_io : Prop :=
  ∀ (path : String) (raw : Option ByteArray) (doc : Document)
    (_h : decodeDocumentData path raw = .ok doc),
    decodeDocument path raw = pure doc

/--
A document with recorded original bytes encodes unchanged to those exact bytes,
regardless of its formatting settings.
-/
def unchanged_bytes : Prop :=
  ∀ (doc : Document) (raw : ByteArray)
    (_h : doc.original = some raw),
    encodeDocument doc doc.text = raw

/--
An unchanged document that has no recorded original file encodes as the UTF-8 bytes of
its text.
-/
def unchanged_without_original : Prop :=
  ∀ (doc : Document)
    (_h : doc.original = none),
    encodeDocument doc doc.text = doc.text.toUTF8

/--
Turning any Lean string into UTF-8 bytes and decoding those bytes recovers the same
string.
-/
def utf8_roundtrip : Prop :=
  ∀ (text : String),
    String.fromUTF8? text.toUTF8 = some text

/--
The UTF-8 decoder rejects every invalid byte sequence instead of silently accepting
corrupt text.
-/
def invalid_utf8_rejected : Prop :=
  ∀ (bytes : ByteArray) (_h : ¬ bytes.IsValidUTF8),
    String.fromUTF8? bytes = none

/--
When there is no input file, the decoder creates an empty document with the requested
path.
-/
def absent_document_is_empty : Prop :=
  ∀ (path : String),
    decodeDocument path none = pure ({path} : Document)

/--
Every accepted save image decodes to its complete saved document, even after edits or
Save As. The check is performed before any write.
-/
def prepared_save_reloads : Prop :=
  ∀ (doc : Document) (text path : String) (bytes : ByteArray) (saved : Document), prepareSave doc text path = .ok (bytes, saved) → decodeDocumentData path (some bytes) = .ok saved

/--
Every accepted save image preserves the exact text supplied by the editor. An encoding
that would lose text is rejected instead of silently changing it.
-/
def prepared_save_preserves_text : Prop :=
  ∀ (doc : Document) (text path : String) (bytes : ByteArray) (saved : Document), prepareSave doc text path = .ok (bytes, saved) → saved.text = text

/--
The accepted saved document records precisely the bytes being passed to the writer,
which connects the later unchanged-file assumption to the actual save payload.
-/
def prepared_save_remembers_bytes : Prop :=
  ∀ (doc : Document) (text path : String) (bytes : ByteArray) (saved : Document), prepareSave doc text path = .ok (bytes, saved) → saved.original = some bytes

/--
A successful decode records exactly the path supplied to the decoder.
-/
def decoded_document_path : Prop :=
  ∀ (path : String) (bytes : ByteArray) (doc : Document), decodeDocumentData path (some bytes) = .ok doc → doc.path = path

/--
Whenever the actual lossless-save body successfully returns, its result contains the
exact input text and a complete document recoverable from its written bytes. The writer
may change the world; no effect-free-write assumption is made.
-/
def lossless_writer_result : Prop :=
  ∀ (writer : String → ByteArray → IO Unit) (doc : Document) (text path : String) (saved : Document), IOCompletes (saveLosslessWith writer doc text path) saved → ∃ bytes, saved.original = some bytes ∧ decodeDocumentData path (some bytes) = .ok saved ∧ saved.text = text ∧ saved.path = path

/--
Every successful execution of saveDocument returns a document whose exact text fits the
budget and whose recorded bytes decode back to that complete document. This is a
postcondition of the real save entry point, not just a separate codec model.
-/
def successful_save_certificate : Prop :=
  ∀ (doc : Document) (text path : String) (overwrite : Bool) (saved : Document), IOCompletes (saveDocument doc text path overwrite) saved → ∃ bytes, saved.original = some bytes ∧ decodeDocumentData saved.path (some bytes) = .ok saved ∧ saved.text = text ∧ saved.text.utf8ByteSize ≤ maxTextBytes

/--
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
