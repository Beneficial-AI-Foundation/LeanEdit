import CODE.LeanEdit

/-! Shared specification vocabulary, not user promises. These definitions describe
successful IO observation and save-policy inputs. They contain no proofs and are
needed to state primary guarantees without duplicating application code. -/

namespace LeanEditSpec

/--SECONDARY SPEC
A successful execution of an actual IO computation, allowing its world token to
change. This observes a return value; it does not assume writes are effect-free. -/
def IOCompletes {α : Type} (action : IO α) (value : α) : Prop :=
  ∃ (before after : Void IO.RealWorld), action before = .ok value after


/--SECONDARY SPEC
The bytes a destination is expected to contain: the recorded original for the same path,
or no file for Save As.
-/
def expectedBytes (doc : Document) (path : String) : Option ByteArray :=
  if path == doc.path then doc.original else none


/--SECONDARY SPEC
The specification-level conflict predicate: refuse a mismatch unless overwrite is
explicit.
-/
def saveConflict (doc : Document) (path : String)
    (existing : Option ByteArray) (overwrite : Bool) : Bool :=
  !overwrite && existing != expectedBytes doc path


/--SECONDARY SPEC
Names the existing post-read save body for specification purposes. The decomposition
specification connects it to the real implementation; the application does not import
this definition.
-/
def checkedSave (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool) : IO Document :=
  saveCheckedBody doc text path existing overwrite


end LeanEditSpec
