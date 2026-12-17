import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.«Privacy & Security».Clipboard

/-!
# Privacy & Security: Clipboard

Existing Local-mode clipboard routes. Native callbacks, the OS and other
programs remain outside a whole-machine confidentiality theorem.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
With Local mode on (the setting for limiting sharing), copied text is read and stored
only in the app's own clipboard, not the clipboard shared with other apps. Storing, Copy
and Cut first check the text-size limit. Copy leaves the selection intact; Cut runs the
separate deletion step after storing the text. This proof assumes that step deletes
correctly; it does not verify it.
-/
def local_clipboard_isolation : Prop :=
  local_clipboard_read ∧
  local_clipboard_write ∧
  local_copy_private ∧
  local_cut_private

end LeanEditSpec
