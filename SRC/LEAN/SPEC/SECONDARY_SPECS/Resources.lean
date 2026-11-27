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

end LeanEditSpec
