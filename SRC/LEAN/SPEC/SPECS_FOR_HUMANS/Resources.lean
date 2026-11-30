import CODE.LeanEdit

/-!
# 5. Resource safety: reject over-budget work before it runs

These specifications bound admitted sizes and shell-output accumulation and reject special or oversized files. They do not reserve RAM or prove whole-app crash freedom; allocation failures in the runtime or native libraries remain possible.
-/

namespace LeanEditSpec

/--PRIMARY SPEC
A request above its budget returns the resource-limit error without executing the
protected IO action.
-/
def budget_rejects_without_effects : Prop :=
  ∀ {α : Type} (used limit : Nat)
    (body : IO α) (_h : limit < used),
    withBudget used limit body = throw budgetError


/--PRIMARY SPEC
The file policy rejects sizes above the configured file limit in either privacy mode.
-/
def oversized_file_rejected : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : Nat)
    (_h : maxFileBytes < size),
    fileAllowed localOnly volumeLocal regular size = false


/--PRIMARY SPEC
The file policy refuses objects not marked as regular files, such as pipes and
directories.
-/
def special_file_rejected : Prop :=
  ∀ (localOnly volumeLocal : Bool) (size : Nat),
    fileAllowed localOnly volumeLocal false size = false


/--PRIMARY SPEC
A shell-output chunk that would exceed the buffer limit is rejected before it is
appended.
-/
def bounded_append_rejects : Prop :=
  ∀ (limit : Nat) (buffer : BoundedBytes limit) (chunk : ByteArray)
    (_h : limit < buffer.data.size + chunk.size),
    appendBounded buffer chunk = .error "Shell output exceeded 1 MiB; command stopped."


/--PRIMARY SPEC
An accepted shell-output append preserves the previous bytes and adds exactly the new
chunk, in order.
-/
def bounded_append_content : Prop :=
  ∀ (limit : Nat) (buffer out : BoundedBytes limit) (chunk : ByteArray)
    (_h : appendBounded buffer chunk = .ok out),
    out.data = buffer.data ++ chunk


/--PRIMARY SPEC
Whenever a shell-output append succeeds, the combined input size fits the declared
buffer limit.
-/
def bounded_append_size : Prop :=
  ∀ (limit : Nat) (buffer out : BoundedBytes limit) (chunk : ByteArray)
    (_h : appendBounded buffer chunk = .ok out),
    buffer.data.size + chunk.size ≤ limit


end LeanEditSpec
