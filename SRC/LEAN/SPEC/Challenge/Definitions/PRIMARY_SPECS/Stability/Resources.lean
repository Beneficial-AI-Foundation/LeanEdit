import CODE.LeanEdit
import SPEC.SECONDARY_SPECS.Stability.Resources

/-!
# Stability: reject over-budget work before it runs

These specifications bound admitted sizes and shell-output accumulation and reject special or oversized files. They do not reserve RAM or prove whole-app crash freedom; allocation failures in the runtime or native libraries remain possible. A limit
is not a live available-memory measurement or reservation; it excludes allocator
overhead, copies and runtime/widget state. There is no theorem here about all
malloc calls, native pointer bounds, or all causes of application crashes.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
The file check admits a file exactly when the supplied metadata marks it as regular,
reports a size of at most 16 MiB, and marks the volume local if Local mode is on.
-/
def file_admission_safety : Prop :=
  oversized_file_rejected ∧
  special_file_rejected ∧
  file_allowed_iff

/--PRIMARY SPEC
Appending Shell output succeeds exactly when the old bytes and the new bytes fit the
buffer limit. Success preserves both byte sequences in order. Shell uses separate
1 MiB buffers for standard output and standard error.
-/
def bounded_shell_output : Prop :=
  bounded_append_rejects ∧
  bounded_append_content ∧
  bounded_append_size ∧
  bounded_append_succeeds_iff

/--PRIMARY SPEC
A size or usage check returns an error without running the supplied action if the
supplied value exceeds the limit. The check compares those two values.
-/
def budget_rejects_without_effects : Prop :=
  ∀ {α : Type} (used limit : Nat)
    (body : IO α) (_h : limit < used),
    withBudget used limit body = throw budgetError

end LeanEditSpec
