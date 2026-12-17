import CODE.LeanEdit

/-!
# Supporting specifications: Resources

Admission arithmetic, accepted metadata and native policy correspondence supporting rejection and buffer guarantees.
-/

namespace LeanEditSpec

/--SECONDARY SPEC
The Lean function exported for native file IO uses exactly this file policy after
converting the machine-sized length to a natural number. Native callers and metadata
remain trusted.
-/
def native_file_policy_connection : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : USize),
    nativeFileAllowed localOnly volumeLocal regular size =
      fileAllowed localOnly volumeLocal regular size.toNat


/--SECONDARY SPEC
Every file request accepted by the policy has a size at or below the configured file
limit.
-/
def admitted_file_size : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : Nat)
    (_h : fileAllowed localOnly volumeLocal regular size = true),
    size ≤ maxFileBytes


/--SECONDARY SPEC
Every file request accepted by the policy is marked as a regular file.
-/
def admitted_file_regular : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : Nat)
    (_h : fileAllowed localOnly volumeLocal regular size = true),
    regular = true


/--SECONDARY SPEC
The numeric admission check accepts exactly the sizes less than or equal to the budget,
including the boundary.
-/
def admitted_iff : Prop :=
  ∀ (used limit : Nat),
    admitted used limit = true ↔ used ≤ limit


/--SECONDARY SPEC
If a combined existing size and extra size fit the budget, each nonnegative component
also fits it.
-/
def admitted_sum_bounds : Prop :=
  ∀ (used extra limit : Nat)
    (_h : admitted (used+extra) limit = true),
    used ≤ limit ∧ extra ≤ limit


/--SECONDARY SPEC
A request within its budget runs exactly the supplied IO action; the gate itself does
not change that action.
-/
def budget_accepts : Prop :=
  ∀ {α : Type} (used limit : Nat) (body : IO α)
    (_h : used ≤ limit),
    withBudget used limit body = body

/--SECONDARY SPEC
The file-size check rejects any file larger than its allowed limit, whether Local mode
is on or off.
-/
def oversized_file_rejected : Prop :=
  ∀ (localOnly volumeLocal regular : Bool) (size : Nat)
    (_h : maxFileBytes < size),
    fileAllowed localOnly volumeLocal regular size = false

/--SECONDARY SPEC
The file check refuses anything not identified as an ordinary file containing saved
data, such as a folder or a direct connection carrying information between programs.
-/
def special_file_rejected : Prop :=
  ∀ (localOnly volumeLocal : Bool) (size : Nat),
    fileAllowed localOnly volumeLocal false size = false

/--SECONDARY SPEC
When collecting results from Shell (the feature for running typed instructions), the app
refuses the next piece of information before adding it if the combined results would
exceed the size limit.
-/
def bounded_append_rejects : Prop :=
  ∀ (limit : Nat) (buffer : BoundedBytes limit) (chunk : ByteArray)
    (_h : limit < buffer.data.size + chunk.size),
    appendBounded buffer chunk = .error "Shell output exceeded 1 MiB; command stopped."

/--SECONDARY SPEC
When more results from a Shell instruction are accepted, all earlier information stays
exactly the same and the new information is added at the end.
-/
def bounded_append_content : Prop :=
  ∀ (limit : Nat) (buffer out : BoundedBytes limit) (chunk : ByteArray)
    (_h : appendBounded buffer chunk = .ok out),
    out.data = buffer.data ++ chunk

/--SECONDARY SPEC
Whenever more results from a Shell instruction are accepted, their combined size stays
within the allowed limit.
-/
def bounded_append_size : Prop :=
  ∀ (limit : Nat) (buffer out : BoundedBytes limit) (chunk : ByteArray)
    (_h : appendBounded buffer chunk = .ok out),
    buffer.data.size + chunk.size ≤ limit

/--SECONDARY SPEC
File admission requires regular-file metadata, an allowed volume and a size within the limit.
-/
def file_allowed_iff : Prop :=
∀ (localOnly volumeLocal regular : Bool) (size : Nat),
    fileAllowed localOnly volumeLocal regular size = true ↔
      regular = true ∧ (localOnly = false ∨ volumeLocal = true) ∧ size ≤ maxFileBytes

/--SECONDARY SPEC
A bounded append succeeds exactly when the combined size fits its buffer limit.
-/
def bounded_append_succeeds_iff : Prop :=
∀ {limit : Nat} (buffer : BoundedBytes limit) (chunk : ByteArray),
    (∃ out, appendBounded buffer chunk = .ok out) ↔
      buffer.data.size + chunk.size ≤ limit

end LeanEditSpec
