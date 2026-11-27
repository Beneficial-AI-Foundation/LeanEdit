import CODE.LeanEdit

/-!
# 1. File integrity: recover unchanged documents

These specifications connect loading, encoding and reloading accepted files. They protect original bytes, including newline and BOM details. They describe the codec and IO wrappers, not successful disk writes or the absence of other writers.
-/

namespace LeanEditSpec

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

end LeanEditSpec
