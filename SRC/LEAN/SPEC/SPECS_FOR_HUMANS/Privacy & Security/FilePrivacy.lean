import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.«Privacy & Security».FilePrivacy

/-!
# 4. File-write privacy: only authorized saves and settings persistence

These specifications prove rejection before writes, the native-facing permission
rules, and that preferences OFF skips storage entirely. Preferences contain only
settings and must use a fixed path and canonical payload. These are component
contracts; native IO and an exhaustive whole-program effect trace remain unproved.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
The file-write policy permits document writes with explicit Save authorization and
settings writes with persistence authorization. Its gate rejects other write purposes.
The file writer rejects an unauthorized document write before file access. The caller
supplies the purpose and authorization flags.
-/
def authorized_file_writes_only : Prop :=
  write_permission_classification ∧
  other_file_writes_rejected ∧
  unrequested_document_write_rejected

/--PRIMARY SPEC
Saving settings is on by default. A settings-save call with permission off skips path
lookup and writing. The file writer also rejects an unauthorized settings write.
Switching the setting off is a separate action that attempts to record OFF using the
previous ON authorization.
-/
def preferences_persistence_control : Prop :=
  preferences_default_on ∧
  actual_preferences_off_no_write ∧
  disabled_preferences_write_rejected

/--PRIMARY SPEC
Enabled settings saving resolves the platform's preference path and supplies a record
containing only four settings: whether to save settings, line wrapping, status display,
and font size. The path check uses the designated file under the supplied base directory.
The payload check accepts only settings in the app's exact storage format.
-/
def preferences_content_and_location : Prop :=
  preferences_payload_only ∧
  preferences_path_fixed ∧
  preferences_payload_valid ∧
  store_preferences_on

end LeanEditSpec
