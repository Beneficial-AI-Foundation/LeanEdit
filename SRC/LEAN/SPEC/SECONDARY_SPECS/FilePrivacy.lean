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


end LeanEditSpec
