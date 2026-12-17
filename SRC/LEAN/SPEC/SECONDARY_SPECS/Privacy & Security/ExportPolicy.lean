import CODE.LeanEdit

/-!
# Privacy & Security: ExportPolicy

Existing Local-mode export and remote-volume gates. These component contracts
do not prove absence of all inbound or outbound network activity.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
An accepted Local-mode file request has volumeLocal true in its supplied metadata. This
does not verify the accuracy of native metadata or prove network isolation.
-/
def admitted_file_is_local : Prop :=
  ∀ (volumeLocal regular : Bool) (size : Nat)
    (_h : fileAllowed true volumeLocal regular size = true),
    volumeLocal = true

/--SECONDARY SPEC
The general Local-mode export gate returns an error without executing the supplied IO
action.
-/
def local_export_rejected : Prop :=
  ∀ {α : Type} (body : IO α),
    withExport true body = throw localError

/--SECONDARY SPEC
When Local mode is disabled, the export gate passes through the supplied IO action
unchanged.
-/
def unrestricted_export : Prop :=
  ∀ {α : Type} (body : IO α),
    withExport false body = body

/--SECONDARY SPEC
With Local mode on, Shell (the feature that runs typed instructions on your computer)
reports an error without running the instruction.
-/
def local_shell_rejected : Prop :=
  ∀ (command input : String) (cwd : Option System.FilePath),
    launchShellWithMode true command input cwd = throw localError

/--SECONDARY SPEC
With Local mode on, Print reports an error before starting to print.
-/
def local_print_rejected : Prop :=
  ∀ (id : String),
    printTextWithMode true id = throw localError

end LeanEditSpec
