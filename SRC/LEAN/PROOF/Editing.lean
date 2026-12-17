import SPEC.SPECS_FOR_HUMANS.Correctness.Editing
import SPEC.SECONDARY_SPECS.Correctness.Editing
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

namespace LeanEditProofs

private theorem split_lines_no_newline (xs : List Char) :
    ∀ line ∈ xs.splitOn '\n', '\n' ∉ line := by
  induction xs with
  | nil => simp
  | cons c cs ih =>
    rw [List.splitOn_cons_eq_ite_modifyHead]
    split
    · simp_all
    · cases h : cs.splitOn '\n' with
      | nil => simp
      | cons hd tl =>
        simp only [List.modifyHead_cons, List.mem_cons, forall_eq_or_imp]
        simp only [h, List.mem_cons, forall_eq_or_imp] at ih
        constructor
        · simp_all
          exact Ne.symm (by assumption)
        · exact ih.2

theorem indent_line_zero : LeanEditSpec.indent_line_zero := by
  unfold LeanEditSpec.indent_line_zero
  intro line
  simp [indentLine]

theorem indent_zero : LeanEditSpec.indent_zero := by
  unfold LeanEditSpec.indent_zero
  intro text
  have zero (line : String) : indentLine line 0 = line := indent_line_zero line
  apply String.toList_inj.mp
  simp [indentText, zero, join, String.toList_split_char,
    String.toList_intercalate, Function.comp_def, List.intercalate_splitOn]

theorem indent_line_roundtrip : LeanEditSpec.indent_line_roundtrip := by
  unfold LeanEditSpec.indent_line_roundtrip
  intro line n hn
  have hpos : (0 : Int) < (n : Int) := by omega
  have hneg : ¬ (0 : Int) < -(n : Int) := by omega
  have hne : (n : Int) ≠ 0 := by omega
  have hnegne : -(n : Int) ≠ 0 := by omega
  simp only [indentLine, beq_iff_eq, hne, hnegne, hpos, hneg, ↓reduceIte, Int.toNat_natCast,
    Int.natAbs_neg, Int.natAbs_natCast]
  have htab : (spaces n ++ line).startsWith '\t' = false := by
    obtain ⟨k, rfl⟩ := Nat.exists_eq_succ_of_ne_zero (by omega : n ≠ 0)
    simp [String.startsWith_char_eq_head?, spaces, List.replicate_succ]
  rw [htab]
  simp only [Bool.false_eq_true, ↓reduceIte]
  have hprefix : ((spaces n ++ line).toList.takeWhile (· == ' ')).length ≥ n := by
    simp [spaces, List.takeWhile_append_of_pos]
  rw [Nat.min_eq_left hprefix]
  apply String.toList_inj.mp
  simp [charSlice, spaces]
  exact List.take_of_length_le (by simp only [String.length_toList, Nat.le_refl])

theorem indent_roundtrip : LeanEditSpec.indent_roundtrip := by
  unfold LeanEditSpec.indent_roundtrip
  intro text n hn
  let lines := (text.split '\n').toList.map (·.copy)
  have hlines : ∀ line ∈ lines, '\n' ∉ line.toList := by
    simp only [lines, String.toList_split_char, List.mem_map]
    intro line ⟨chars, hm, heq⟩
    subst line
    simpa using split_lines_no_newline text.toList chars hm
  have hne : lines ≠ [] := by
    simp [lines, String.toList_split_char]
  have hpos : (0 : Int) < (n : Int) := by omega
  have hnz : (n : Int) ≠ 0 := by omega
  have hadded : ∀ line ∈ lines.map (fun line => indentLine line (n : Int)), '\n' ∉ line.toList := by
    intro line hm
    obtain ⟨original, ho, rfl⟩ := List.mem_map.mp hm
    simp only [indentLine, beq_iff_eq, hnz, hpos, ↓reduceIte, Int.toNat_natCast]
    simp [spaces, hlines original ho]
  have hsplit := String.toList_split_intercalate (c := '\n') hadded
  simp only [List.map_eq_nil_iff, hne, ↓reduceIte] at hsplit
  change ((("\n" : String).intercalate (lines.map (fun line => indentLine line (n : Int)))).split '\n').toList.map (·.copy) = lines.map (fun line => indentLine line (n : Int)) at hsplit
  change join (((join (lines.map (fun line => indentLine line (n : Int)))).split '\n').toList.map (·.copy) |>.map (fun line => indentLine line (-(n : Int)))) = text
  unfold join at *
  rw [hsplit]
  simp only [List.map_map, Function.comp_def, indent_line_roundtrip _ n hn]
  apply String.toList_inj.mp
  simp [lines, String.toList_split_char, String.toList_intercalate, Function.comp_def, List.intercalate_splitOn]

theorem indent_text_positive : LeanEditSpec.indent_text_positive := by
  intro text n hn
  simp [indentText, indentLine, hn, Nat.ne_of_gt hn]

theorem indentation_preserves_text : LeanEditSpec.indentation_preserves_text := by
  unfold LeanEditSpec.indentation_preserves_text
  exact ⟨indent_roundtrip, indent_zero, indent_text_positive⟩

end LeanEditProofs
