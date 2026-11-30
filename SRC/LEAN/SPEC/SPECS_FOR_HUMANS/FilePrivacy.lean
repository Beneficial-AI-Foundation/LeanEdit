import CODE.LeanEdit

/-!
# 4. File-write privacy: only authorized saves and settings persistence

These specifications prove rejection before writes, the native-facing permission
rules, and that preferences OFF skips storage entirely. Preferences contain only
settings and must use a fixed path and canonical payload. These are component
contracts; native IO and an exhaustive whole-program effect trace remain unproved.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
The file-write policy accepts exactly an explicit document-save request or a preference-
file request while persistence is authorized. Every other purpose is rejected.
-/
def write_permission_classification : Prop :=
  ∀ (kind : FileWriteKind) (userSave preferencesOn : Bool), writeAllowed kind userSave preferencesOn = true ↔ (kind = .document ∧ userSave = true) ∨ (kind = .preferences ∧ preferencesOn = true)


/--PRIMARY SPEC
A write request classified as any purpose other than saving a document or preferences is
refused before its IO action runs.
-/
def other_file_writes_rejected : Prop :=
  ∀ {α : Type} (userSave preferencesOn : Bool) (body : IO α), withWritePermission .other userSave preferencesOn body = throw (IO.userError "File write was not authorized by Save or enabled preferences.")


/--PRIMARY SPEC
Without explicit Save authorization, the actual file-writing entry point rejects a
document write before reaching native filesystem operations.
-/
def unrequested_document_write_rejected : Prop :=
  ∀ (preferencesOn : Bool) (path : String) (bytes : ByteArray), writeFileFor .document false preferencesOn path bytes = throw (IO.userError "File write was not authorized by Save or enabled preferences.")


/--PRIMARY SPEC
The actual file-writing entry point refuses a preferences write when persistence is not
authorized.
-/
def disabled_preferences_write_rejected : Prop :=
  ∀ (userSave : Bool) (path : String) (bytes : ByteArray), writeFileFor .preferences userSave false path bytes = throw (IO.userError "File write was not authorized by Save or enabled preferences.")


/--PRIMARY SPEC
Saving the preferences file is enabled in the default settings.
-/
def preferences_default_on : Prop :=
  ({} : Preferences).saveFile = true


/--PRIMARY SPEC
The actual preferences-storage function performs no path lookup or file write when
persistence is OFF.
-/
def actual_preferences_off_no_write : Prop :=
  ∀ (p : Preferences), storePreferences false p = pure ()


/--PRIMARY SPEC
When enabled, the persistence function supplies exactly the serialized Preferences value
to its writer. This type contains only the save switch, wrapping, status visibility and
font size; no document, clipboard, search or path field is serialized.
-/
def preferences_payload_only : Prop :=
  ∀ (p : Preferences) (writer : ByteArray → IO Unit), persistPreferencesWith true p writer = writer (encodePreferences p)


/--PRIMARY SPEC
The native writer accepts a preferences destination only when it is exactly the
single preferences filename under the supplied home directory. -/
def preferences_path_fixed : Prop :=
  ∀ (path home : String), preferencesPathAllowed path home = true ↔ path = preferencesFilePath home


/--PRIMARY SPEC
Every payload admitted by the native preferences gate is the canonical serialization
of a successfully parsed settings value; arbitrary document data is not admitted. -/
def preferences_payload_valid : Prop :=
  ∀ (bytes : ByteArray), preferencesPayloadAllowed bytes = true →
    ∃ p, decodePreferences bytes = .ok p ∧ bytes = encodePreferences p

end LeanEditSpec
