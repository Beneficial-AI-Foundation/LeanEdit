import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.«Privacy & Security».ExportPolicy

/-!
# Privacy & Security: ExportPolicy

Existing Local-mode export and remote-volume gates. These component contracts
do not prove absence of all inbound or outbound network activity.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
With Local mode on (the setting for limiting sharing), Shell (running typed
instructions) and Print each report an error before their command or printing action
runs.
-/
def local_shell_and_print_rejected : Prop :=
  local_shell_rejected ∧
  local_print_rejected

/--PRIMARY SPEC
With Local mode on (the setting for limiting sharing), the file check rejects storage
whose supplied information marks it as non-local, such as a network drive. Native code
must supply accurate information; this is not a proof of complete network isolation.
-/
def remote_file_rejected : Prop :=
  ∀ (regular : Bool) (size : Nat),
    fileAllowed true false regular size = false

end LeanEditSpec
