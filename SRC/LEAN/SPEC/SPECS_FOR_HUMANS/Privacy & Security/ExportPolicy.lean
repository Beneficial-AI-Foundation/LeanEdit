import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.«Privacy & Security».ExportPolicy

/-!
# Privacy & Security: ExportPolicy

Existing Local-mode export and remote-volume gates. These component contracts
do not prove absence of all inbound or outbound network activity.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
With Local mode on, requests through the editor's Shell and Print entry points return
an error before the supplied command or printing action runs.
-/
def local_shell_and_print_rejected : Prop :=
  local_shell_rejected ∧
  local_print_rejected

/--PRIMARY SPEC
With Local mode on, the file check rejects volumes marked non-local by the supplied
native metadata, such as a network drive. The check relies on that metadata.
-/
def remote_file_rejected : Prop :=
  ∀ (regular : Bool) (size : Nat),
    fileAllowed true false regular size = false

end LeanEditSpec
