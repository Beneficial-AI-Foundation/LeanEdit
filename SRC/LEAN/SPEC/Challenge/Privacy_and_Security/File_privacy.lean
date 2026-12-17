import Challenge.Definitions.PRIMARY_SPECS.Privacy_and_Security.FilePrivacy

namespace LeanEditProofs

/-- The permission check allows document saves only when marked as explicitly requested, and settings saves only when permission is on. It rejects every other purpose before running the write, and refuses unrequested document writes before file access. These checks rely on the rest of the app correctly marking which requests have permission. They do not cover every other action the app might perform. -/
theorem authorized_file_writes_only : LeanEditSpec.authorized_file_writes_only := sorry

/-- Enabled settings saving supplies only four choices for saving: whether to save settings, whether long lines wrap on screen, whether to show status information, and text size. Document text, copied text, searches and file locations are excluded. The settings checks accept only the designated settings-file location under the supplied user folder and valid settings in the app's exact storage format. This proof assumes the separate software that accesses files works correctly. -/
theorem preferences_content_and_location : LeanEditSpec.preferences_content_and_location := sorry

/-- Saving app settings is on by default. A settings-save attempt with permission off does nothing: it neither looks up a destination nor writes a file. The file writer also rejects unauthorized settings writes. This concerns attempts with permission off, not the separate action of switching the setting off. -/
theorem preferences_persistence_control : LeanEditSpec.preferences_persistence_control := sorry

end LeanEditProofs
