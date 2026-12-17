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
The permission check allows document saves only when marked as explicitly requested, and
settings saves only when permission is on. It rejects every other purpose before running
the write, and refuses unrequested document writes before file access. These checks rely
on the rest of the app correctly marking which requests have permission. They do not
cover every other action the app might perform.
-/
def authorized_file_writes_only : Prop :=
  write_permission_classification ∧
  other_file_writes_rejected ∧
  unrequested_document_write_rejected

/--PRIMARY SPEC
Saving app settings is on by default. A settings-save attempt with permission off does
nothing: it neither looks up a destination nor writes a file. The file writer also
rejects unauthorized settings writes. This concerns attempts with permission off, not
the separate action of switching the setting off.
-/
def preferences_persistence_control : Prop :=
  preferences_default_on ∧
  actual_preferences_off_no_write ∧
  disabled_preferences_write_rejected

/--PRIMARY SPEC
Enabled settings saving supplies only four choices for saving: whether to save settings,
whether long lines wrap on screen, whether to show status information, and text size.
Document text, copied text, searches and file locations are excluded. The settings
checks accept only the designated settings-file location under the supplied user folder
and valid settings in the app's exact storage format. This proof assumes the separate
software that accesses files works correctly.
-/
def preferences_content_and_location : Prop :=
  preferences_payload_only ∧
  preferences_path_fixed ∧
  preferences_payload_valid

end LeanEditSpec
