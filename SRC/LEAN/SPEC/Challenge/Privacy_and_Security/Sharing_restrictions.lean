import Challenge.Definitions.PRIMARY_SPECS.Privacy_and_Security.ExportPolicy

namespace LeanEditProofs

/-- With Local mode on, the file check rejects volumes marked non-local by the supplied native metadata, such as a network drive. The check relies on that metadata. -/
theorem remote_file_rejected : LeanEditSpec.remote_file_rejected := sorry

/-- With Local mode on, requests through the editor's Shell and Print entry points return an error before the supplied command or printing action runs. -/
theorem local_shell_and_print_rejected : LeanEditSpec.local_shell_and_print_rejected := sorry

end LeanEditProofs
