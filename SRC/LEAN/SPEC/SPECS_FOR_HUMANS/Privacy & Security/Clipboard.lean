import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.«Privacy & Security».Clipboard

/-!
# Privacy & Security: Clipboard

Existing Local-mode clipboard routes. Native callbacks, the OS and other
programs remain outside a whole-machine confidentiality theorem.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
In Local mode, the editor's clipboard read and write use its in-process buffer.
The editor checks the text-size limit before storing. Copy skips the supplied deletion
action. Cut runs that action only after storing succeeds. The Tcl-facing private
append operation checks the combined UTF-8 size before updating the same buffer.
-/
def local_clipboard_isolation : Prop :=
  local_clipboard_read ∧
  local_clipboard_write ∧
  local_copy_private ∧
  local_cut_private ∧
  tcl_private_clipboard_append

end LeanEditSpec
