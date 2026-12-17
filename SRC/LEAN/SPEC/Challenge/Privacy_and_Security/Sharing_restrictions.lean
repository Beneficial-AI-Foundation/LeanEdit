import Challenge.Definitions.PRIMARY_SPECS.Privacy_and_Security.ExportPolicy

namespace LeanEditProofs

/-- With Local mode on (the setting for limiting sharing), the file check rejects storage whose supplied information marks it as non-local, such as a network drive. Native code must supply accurate information; this is not a proof of complete network isolation. -/
theorem remote_file_rejected : LeanEditSpec.remote_file_rejected := sorry

/-- With Local mode on (the setting for limiting sharing), Shell (running typed instructions) and Print each report an error before their command or printing action runs. -/
theorem local_shell_and_print_rejected : LeanEditSpec.local_shell_and_print_rejected := sorry

end LeanEditProofs
