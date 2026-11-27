import CODE.LeanEdit

/-!
# 4. Resource safety: reject over-budget work before it runs

These specifications bound admitted sizes and shell-output accumulation and reject special or oversized files. They do not reserve RAM or prove whole-app crash freedom; allocation failures in the runtime or native libraries remain possible.
-/

namespace LeanEditSpec

/--
A request above its budget returns the resource-limit error without executing the
protected IO action.
-/
def budget_rejects_without_effects : Prop :=
  ∀ {α : Type} (used limit : Nat)
    (body : IO α) (_h : limit < used),
    withBudget used limit body = throw budgetError

/--
The file policy rejects sizes above the configured file limit in either privacy mode.
-/
def oversized_file_rejected : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : Nat)
    (_h : maxFileBytes < size),
    fileAllowed localOnly volumeLocal regular size = false

/--
The file policy refuses objects not marked as regular files, such as pipes and
directories.
-/
def special_file_rejected : Prop :=
  ∀ (localOnly volumeLocal : Bool) (size : Nat),
    fileAllowed localOnly volumeLocal false size = false

/--
The Lean function exported for native file IO uses exactly this file policy after
converting the machine-sized length to a natural number. Native callers and metadata
remain trusted.
-/
def native_file_policy_connection : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : USize),
    nativeFileAllowed localOnly volumeLocal regular size =
      fileAllowed localOnly volumeLocal regular size.toNat

/--
Every file request accepted by the policy has a size at or below the configured file
limit.
-/
def admitted_file_size : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : Nat)
    (_h : fileAllowed localOnly volumeLocal regular size = true),
    size ≤ maxFileBytes

/--
Every file request accepted by the policy is marked as a regular file.
-/
def admitted_file_regular : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : Nat)
    (_h : fileAllowed localOnly volumeLocal regular size = true),
    regular = true

/--
A shell-output chunk that would exceed the buffer limit is rejected before it is
appended.
-/
def bounded_append_rejects : Prop :=
  ∀ (limit : Nat) (buffer : BoundedBytes limit) (chunk : ByteArray)
    (_h : limit < buffer.data.size + chunk.size),
    appendBounded buffer chunk = .error "Shell output exceeded 1 MiB; command stopped."

/--
An accepted shell-output append preserves the previous bytes and adds exactly the new
chunk, in order.
-/
def bounded_append_content : Prop :=
  ∀ (limit : Nat) (buffer out : BoundedBytes limit) (chunk : ByteArray)
    (_h : appendBounded buffer chunk = .ok out),
    out.data = buffer.data ++ chunk

/--
Whenever a shell-output append succeeds, the combined input size fits the declared
buffer limit.
-/
def bounded_append_size : Prop :=
  ∀ (limit : Nat) (buffer out : BoundedBytes limit) (chunk : ByteArray)
    (_h : appendBounded buffer chunk = .ok out),
    buffer.data.size + chunk.size ≤ limit

/--
The numeric admission check accepts exactly the sizes less than or equal to the budget,
including the boundary.
-/
def admitted_iff : Prop :=
  ∀ (used limit : Nat),
    admitted used limit = true ↔ used ≤ limit

/--
If a combined existing size and extra size fit the budget, each nonnegative component
also fits it.
-/
def admitted_sum_bounds : Prop :=
  ∀ (used extra limit : Nat)
    (_h : admitted (used+extra) limit = true),
    used ≤ limit ∧ extra ≤ limit

/--
A request within its budget runs exactly the supplied IO action; the gate itself does
not change that action.
-/
def budget_accepts : Prop :=
  ∀ {α : Type} (used limit : Nat) (body : IO α)
    (_h : used ≤ limit),
    withBudget used limit body = body

end LeanEditSpec
