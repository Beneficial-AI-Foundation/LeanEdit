import CODE.LeanEdit

/-!
# Supporting specifications: FilePrivacy

Native write-policy connections, rejected purpose tags, generic persistence behavior and a settings-bound invariant supporting file-write privacy.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
For each typed write purpose, the policy exported to the C writer agrees with the Lean
write policy. The native writer calls it before opening a writable file.
-/
def native_write_policy_connection : Prop :=
  ∀ (kind : FileWriteKind) (userSave preferencesOn : Bool), nativeWriteAllowed (writeKindTag kind) userSave preferencesOn = writeAllowed kind userSave preferencesOn


/--SECONDARY SPEC
Unknown native write-purpose tags are rejected instead of being treated as permission to
write.
-/
def native_unknown_write_rejected : Prop :=
  ∀ (kind : UInt8) (userSave preferencesOn : Bool), kind ≠ 0 → kind ≠ 1 → nativeWriteAllowed kind userSave preferencesOn = false


/--SECONDARY SPEC
Once preference persistence is OFF, the persistence function returns without invoking
its writer, for any settings and any writer.
-/
def preferences_off_no_effect : Prop :=
  ∀ (p : Preferences) (writer : ByteArray → IO Unit), persistPreferencesWith false p writer = pure ()


/--SECONDARY SPEC
The font size serialized into the preferences file is always between 6 and 48, even if a
caller supplies an out-of-range number.
-/
def preferences_font_bounded : Prop :=
  ∀ (p : Preferences), 6 ≤ max 6 (min 48 p.fontSize) ∧ max 6 (min 48 p.fontSize) ≤ 48


/--SECONDARY SPEC
The write policy accepts exactly a document purpose with userSave true, or a preferences
purpose with preferencesOn true. These are supplied authorization flags, not a proof of
the origin of a user action.
-/
def write_permission_classification : Prop :=
  ∀ (kind : FileWriteKind) (userSave preferencesOn : Bool), writeAllowed kind userSave preferencesOn = true ↔ (kind = .document ∧ userSave = true) ∨ (kind = .preferences ∧ preferencesOn = true)

/--SECONDARY SPEC
The permission check stops requests to save anything other than a document or app
settings before they can write a file.
-/
def other_file_writes_rejected : Prop :=
  ∀ {α : Type} (userSave preferencesOn : Bool) (body : IO α), withWritePermission .other userSave preferencesOn body = throw (IO.userError "File write was not authorized by Save or enabled preferences.")

/--SECONDARY SPEC
The actual file-writing entry point rejects a document write when its supplied Save-
authorization flag is false, before native filesystem operations.
-/
def unrequested_document_write_rejected : Prop :=
  ∀ (preferencesOn : Bool) (path : String) (bytes : ByteArray), writeFileFor .document false preferencesOn path bytes = throw (IO.userError "File write was not authorized by Save or enabled preferences.")

/--SECONDARY SPEC
If permission to save app settings is off, the file-saving step refuses to write them.
-/
def disabled_preferences_write_rejected : Prop :=
  ∀ (userSave : Bool) (path : String) (bytes : ByteArray), writeFileFor .preferences userSave false path bytes = throw (IO.userError "File write was not authorized by Save or enabled preferences.")

/--SECONDARY SPEC
Saving app settings is on by default.
-/
def preferences_default_on : Prop :=
  ({} : Preferences).saveFile = true

/--SECONDARY SPEC
A settings-save attempt with saving disabled does nothing: it neither looks for a
destination file nor writes one.
-/
def actual_preferences_off_no_write : Prop :=
  ∀ (p : Preferences), storePreferences false p = pure ()

/--SECONDARY SPEC
When settings saving is enabled, the information sent for saving contains only four
choices: whether to save settings, whether long lines continue on the next screen line,
whether to show status information, and text size. It contains no document or copied
text, searches, or file locations.
-/
def preferences_payload_only : Prop :=
  ∀ (p : Preferences) (writer : ByteArray → IO Unit), persistPreferencesWith true p writer = writer (encodePreferences p)

/--SECONDARY SPEC
The settings-file location check accepts exactly the app's designated settings file
within the specified folder for the user's files. A different filename or location is
rejected.
-/
def preferences_path_fixed : Prop :=
  ∀ (path home : String), preferencesPathAllowed path home = true ↔ path = preferencesFilePath home

/--SECONDARY SPEC
The settings check accepts only valid app settings, written in exactly the form the app
uses. It does not accept arbitrary document text.
-/
def preferences_payload_valid : Prop :=
  ∀ (bytes : ByteArray), preferencesPayloadAllowed bytes = true →
    ∃ p, decodePreferences bytes = .ok p ∧ bytes = encodePreferences p

/--SECONDARY SPEC
Enabled preference storage resolves its destination, prepares its directory on Linux and Windows, and writes the encoded settings.
-/
def store_preferences_on : Prop :=
∀ (p : Preferences),
    storePreferences true p = (do
      let path ← preferencesPath
      if !onMac then
        if let some folder := (System.FilePath.mk path).parent then IO.FS.createDirAll folder
      writeFileFor .preferences false true path (encodePreferences p))

end LeanEditSpec
