import SPEC.SPECS_FOR_HUMANS.«Privacy & Security».FilePrivacy
import SPEC.SECONDARY_SPECS.«Privacy & Security».FilePrivacy
import Init.Data.ByteArray.Lemmas
import Init.Data.String.Lemmas

namespace LeanEditProofs

theorem write_permission_classification : LeanEditSpec.write_permission_classification := by
  unfold LeanEditSpec.write_permission_classification
  intro kind userSave preferencesOn
  cases kind <;> simp [writeAllowed]

theorem other_file_writes_rejected : LeanEditSpec.other_file_writes_rejected := by
  unfold LeanEditSpec.other_file_writes_rejected
  intro α userSave preferencesOn body
  rfl

theorem unrequested_document_write_rejected : LeanEditSpec.unrequested_document_write_rejected := by
  unfold LeanEditSpec.unrequested_document_write_rejected
  intro preferencesOn path bytes
  rfl

theorem disabled_preferences_write_rejected : LeanEditSpec.disabled_preferences_write_rejected := by
  unfold LeanEditSpec.disabled_preferences_write_rejected
  intro userSave path bytes
  rfl

theorem native_write_policy_connection : LeanEditSpec.native_write_policy_connection := by
  unfold LeanEditSpec.native_write_policy_connection
  intro kind userSave preferencesOn
  cases kind <;> rfl

theorem native_unknown_write_rejected : LeanEditSpec.native_unknown_write_rejected := by
  unfold LeanEditSpec.native_unknown_write_rejected
  intro kind userSave preferencesOn h0 h1
  simp [nativeWriteAllowed, h0, h1]

theorem preferences_default_on : LeanEditSpec.preferences_default_on := by
  unfold LeanEditSpec.preferences_default_on
  rfl

theorem preferences_off_no_effect : LeanEditSpec.preferences_off_no_effect := by
  unfold LeanEditSpec.preferences_off_no_effect
  intro p writer
  rfl

theorem actual_preferences_off_no_write : LeanEditSpec.actual_preferences_off_no_write := by
  unfold LeanEditSpec.actual_preferences_off_no_write
  intro p
  rfl

theorem preferences_payload_only : LeanEditSpec.preferences_payload_only := by
  unfold LeanEditSpec.preferences_payload_only
  intro p writer
  rfl

theorem preferences_font_bounded : LeanEditSpec.preferences_font_bounded := by
  unfold LeanEditSpec.preferences_font_bounded
  intro p
  omega

theorem preferences_path_fixed : LeanEditSpec.preferences_path_fixed := by
  unfold LeanEditSpec.preferences_path_fixed
  intro path home
  simp [preferencesPathAllowed]

theorem preferences_payload_valid : LeanEditSpec.preferences_payload_valid := by
  unfold LeanEditSpec.preferences_payload_valid
  intro bytes h
  unfold preferencesPayloadAllowed at h
  split at h
  next p decoded =>
    refine ⟨p, decoded, ?_⟩
    change (bytes.data == (encodePreferences p).data) = true at h
    exact ByteArray.ext (eq_of_beq h)
  next => contradiction

theorem authorized_file_writes_only : LeanEditSpec.authorized_file_writes_only := by
  unfold LeanEditSpec.authorized_file_writes_only
  exact ⟨write_permission_classification, other_file_writes_rejected, unrequested_document_write_rejected⟩

theorem preferences_persistence_control : LeanEditSpec.preferences_persistence_control := by
  unfold LeanEditSpec.preferences_persistence_control
  exact ⟨preferences_default_on, actual_preferences_off_no_write, disabled_preferences_write_rejected⟩

theorem store_preferences_on : LeanEditSpec.store_preferences_on := by
  intro p
  rfl

theorem preferences_content_and_location : LeanEditSpec.preferences_content_and_location := by
  unfold LeanEditSpec.preferences_content_and_location
  exact ⟨preferences_payload_only, preferences_path_fixed,
    preferences_payload_valid, store_preferences_on⟩

end LeanEditProofs
