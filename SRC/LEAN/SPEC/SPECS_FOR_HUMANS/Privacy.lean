import CODE.LeanEdit

/-!
# 3. Local-mode privacy: block application export routes

These specifications cover private in-app clipboard routes, effect-free Shell and Print rejection, and the local-volume admission policy. The Lean routes are proved; C/Tcl integration is tested. Native IO, OS paging, cloud sync and other programs remain outside a machine-wide confidentiality theorem.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
With Local mode enabled, the actual Shell entry point returns the Local-mode error
without launching its command.
-/
def local_shell_rejected : Prop :=
  ∀ (command input : String) (cwd : Option System.FilePath),
    launchShellWithMode true command input cwd = throw localError


/--PRIMARY SPEC
With Local mode enabled, the actual Print entry point returns the Local-mode error
without running the print body.
-/
def local_print_rejected : Prop :=
  ∀ (id : String),
    printTextWithMode true id = throw localError


/--PRIMARY SPEC
The file-admission policy refuses a volume marked non-local whenever Local mode is
enabled.
-/
def remote_file_rejected : Prop :=
  ∀ (regular : Bool) (size : Nat),
    fileAllowed true false regular size = false


/--PRIMARY SPEC
The actual Local-mode clipboard reader reads the app-owned memory reference, without
calling the OS clipboard command.
-/
def local_clipboard_read : Prop :=
  getClipboardWithMode true = privateClipboard.get


/--PRIMARY SPEC
The actual Local-mode clipboard writer checks the text budget and then writes only the
app-owned memory reference, without invoking the OS clipboard command.
-/
def local_clipboard_write : Prop :=
  ∀ (value : String), setClipboardWithMode true value = withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value)


/--PRIMARY SPEC
Copy in Local mode stores the selected value in the app-owned clipboard. It neither
invokes the system-clipboard branch nor deletes the selection.
-/
def local_copy_private : Prop :=
  ∀ (value : String) (deletion : IO Unit), copyOrCutWithMode true value false deletion = withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value)


/--PRIMARY SPEC
Cut in Local mode first stores text in the private clipboard, then performs the supplied
selection deletion. The clipboard step has no OS clipboard call; the native widget
deletion remains trusted.
-/
def local_cut_private : Prop :=
  ∀ (value : String) (deletion : IO Unit), copyOrCutWithMode true value true deletion = (withBudget value.utf8ByteSize maxTextBytes (privateClipboard.set value) *> deletion)


end LeanEditSpec
