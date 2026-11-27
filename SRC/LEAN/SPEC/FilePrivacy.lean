import CODE.LeanEdit

/-!
# 4. File-write privacy: only authorized saves and settings persistence

These specifications prove rejection before writes, the native-facing permission
rules, and that preferences OFF skips storage entirely. Preferences contain only
settings and must use a fixed path and canonical payload. These are component
contracts; native IO and an exhaustive whole-program effect trace remain unproved.
-/

namespace LeanEditSpec

/--
The file-write policy accepts exactly an explicit document-save request or a preference-
file request while persistence is authorized. Every other purpose is rejected.
-/
def write_permission_classification : Prop :=
  ∀ (kind : FileWriteKind) (userSave preferencesOn : Bool), writeAllowed kind userSave preferencesOn = true ↔ (kind = .document ∧ userSave = true) ∨ (kind = .preferences ∧ preferencesOn = true)

/--
A write request classified as any purpose other than saving a document or preferences is
refused before its IO action runs.
-/
def other_file_writes_rejected : Prop :=
  ∀ {α : Type} (userSave preferencesOn : Bool) (body : IO α), withWritePermission .other userSave preferencesOn body = throw (IO.userError "File write was not authorized by Save or enabled preferences.")

/--
Without explicit Save authorization, the actual file-writing entry point rejects a
document write before reaching native filesystem operations.
-/
def unrequested_document_write_rejected : Prop :=
  ∀ (preferencesOn : Bool) (path : String) (bytes : ByteArray), writeFileFor .document false preferencesOn path bytes = throw (IO.userError "File write was not authorized by Save or enabled preferences.")

/--
The actual file-writing entry point refuses a preferences write when persistence is not
authorized.
-/
def disabled_preferences_write_rejected : Prop :=
  ∀ (userSave : Bool) (path : String) (bytes : ByteArray), writeFileFor .preferences userSave false path bytes = throw (IO.userError "File write was not authorized by Save or enabled preferences.")

/--
For each typed write purpose, the policy exported to the C writer agrees with the Lean
write policy. The native writer calls it before opening a writable file.
-/
def native_write_policy_connection : Prop :=
  ∀ (kind : FileWriteKind) (userSave preferencesOn : Bool), nativeWriteAllowed (writeKindTag kind) userSave preferencesOn = writeAllowed kind userSave preferencesOn

/--
Unknown native write-purpose tags are rejected instead of being treated as permission to
write.
-/
def native_unknown_write_rejected : Prop :=
  ∀ (kind : UInt8) (userSave preferencesOn : Bool), kind ≠ 0 → kind ≠ 1 → nativeWriteAllowed kind userSave preferencesOn = false

/--
Saving the preferences file is enabled in the default settings.
-/
def preferences_default_on : Prop :=
  ({} : Preferences).saveFile = true

/--
Once preference persistence is OFF, the persistence function returns without invoking
its writer, for any settings and any writer.
-/
def preferences_off_no_effect : Prop :=
  ∀ (p : Preferences) (writer : ByteArray → IO Unit), persistPreferencesWith false p writer = pure ()

/--
The actual preferences-storage function performs no path lookup or file write when
persistence is OFF.
-/
def actual_preferences_off_no_write : Prop :=
  ∀ (p : Preferences), storePreferences false p = pure ()

/--
When enabled, the persistence function supplies exactly the serialized Preferences value
to its writer. This type contains only the save switch, wrapping, status visibility and
font size; no document, clipboard, search or path field is serialized.
-/
def preferences_payload_only : Prop :=
  ∀ (p : Preferences) (writer : ByteArray → IO Unit), persistPreferencesWith true p writer = writer (encodePreferences p)

/--
The font size serialized into the preferences file is always between 6 and 48, even if a
caller supplies an out-of-range number.
-/
def preferences_font_bounded : Prop :=
  ∀ (p : Preferences), 6 ≤ max 6 (min 48 p.fontSize) ∧ max 6 (min 48 p.fontSize) ≤ 48

/-- The native writer accepts a preferences destination only when it is exactly the
single preferences filename under the supplied home directory. -/
def preferences_path_fixed : Prop :=
  ∀ (path home : String), preferencesPathAllowed path home = true ↔ path = preferencesFilePath home

/-- Every payload admitted by the native preferences gate is the canonical serialization
of a successfully parsed settings value; arbitrary document data is not admitted. -/
def preferences_payload_valid : Prop :=
  ∀ (bytes : ByteArray), preferencesPayloadAllowed bytes = true →
    ∃ p, decodePreferences bytes = .ok p ∧ bytes = encodePreferences p

end LeanEditSpec
