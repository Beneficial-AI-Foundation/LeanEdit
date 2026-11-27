import CODE.LeanEdit

/-!
# 3. Local-mode privacy: block application export routes

These specifications cover effect-free Shell and Print rejection and the local-volume admission policy. They do not prove machine-wide confidentiality: native IO, clipboard behavior, cloud sync and other programs need additional models or checks.
-/

namespace LeanEditSpec

/--
With Local mode enabled, the actual Shell entry point returns the Local-mode error
without launching its command.
-/
def local_shell_rejected : Prop :=
  ∀ (command input : String) (cwd : Option System.FilePath),
    launchShellWithMode true command input cwd = throw localError

/--
With Local mode enabled, the actual Print entry point returns the Local-mode error
without running the print body.
-/
def local_print_rejected : Prop :=
  ∀ (id : String),
    printTextWithMode true id = throw localError

/--
The file-admission policy refuses a volume marked non-local whenever Local mode is
enabled.
-/
def remote_file_rejected : Prop :=
  ∀ (regular : Bool) (size : Nat),
    fileAllowed true false regular size = false

/--
If the Local-mode file policy accepts a request, the supplied volume metadata must mark
that volume as local.
-/
def admitted_file_is_local : Prop :=
  ∀ (volumeLocal regular : Bool) (size : Nat)
    (_h : fileAllowed true volumeLocal regular size = true),
    volumeLocal = true

/--
The general Local-mode export gate returns an error without executing the supplied IO
action.
-/
def local_export_rejected : Prop :=
  ∀ {α : Type} (body : IO α),
    withExport true body = throw localError

/--
When Local mode is disabled, the export gate passes through the supplied IO action
unchanged.
-/
def unrestricted_export : Prop :=
  ∀ {α : Type} (body : IO α),
    withExport false body = body

end LeanEditSpec
