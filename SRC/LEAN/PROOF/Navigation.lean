import SPEC.SPECS_FOR_HUMANS.Correctness.Navigation
import SPEC.SECONDARY_SPECS.Correctness.Navigation
import Init.Data.String.Lemmas
import Init.Data.ByteArray.Lemmas

namespace LeanEditProofs

private theorem dropWhile_length_le (p : Char → Bool) (xs : List Char) :
    (xs.dropWhile p).length ≤ xs.length := by
  have h := congrArg List.length (List.takeWhile_append_dropWhile (p := p) (l := xs))
  simp only [List.length_append] at h
  omega

theorem slice_length : LeanEditSpec.slice_length := by
  unfold LeanEditSpec.slice_length
  intro text first last
  simp [charSlice, String.length_toList]

theorem slice_bounded : LeanEditSpec.slice_bounded := by
  unfold LeanEditSpec.slice_bounded
  intro text first last
  rw [slice_length text first last]
  exact Nat.min_le_left _ _

theorem slice_no_growth : LeanEditSpec.slice_no_growth := by
  unfold LeanEditSpec.slice_no_growth
  intro text first last
  rw [slice_length text first last]
  omega

theorem slice_reversed_empty : LeanEditSpec.slice_reversed_empty := by
  unfold LeanEditSpec.slice_reversed_empty
  intro text first last h
  simp [charSlice, Nat.sub_eq_zero_of_le h]

theorem word_forward_bounds : LeanEditSpec.word_forward_bounds := by
  unfold LeanEditSpec.word_forward_bounds
  intro text offset
  unfold wordBoundary wordBoundaryBy
  simp only [↓reduceIte, String.length_toList]
  have h₁ := dropWhile_length_le (fun c => isWordChar c.val)
    (text.toList.drop (min offset text.length))
  have h₂ := dropWhile_length_le (fun c => !isWordChar c.val)
    ((text.toList.drop (min offset text.length)).dropWhile (fun c => isWordChar c.val))
  simp only [List.length_drop, String.length_toList] at h₁
  omega

theorem word_backward_bounds : LeanEditSpec.word_backward_bounds := by
  unfold LeanEditSpec.word_backward_bounds
  intro text offset
  unfold wordBoundary wordBoundaryBy
  simp only [Bool.false_eq_true, ↓reduceIte, String.length_toList]
  have h₁ := dropWhile_length_le (fun c => !isWordChar c.val)
    (text.toList.take (min offset text.length)).reverse
  have h₂ := dropWhile_length_le (fun c => isWordChar c.val)
    ((text.toList.take (min offset text.length)).reverse.dropWhile (fun c => !isWordChar c.val))
  simp only [List.length_reverse, List.length_take, String.length_toList] at h₁
  omega

theorem word_navigation_bounded : LeanEditSpec.word_navigation_bounded := by
  unfold LeanEditSpec.word_navigation_bounded
  intro text offset forward
  cases forward
  · exact Nat.le_trans (word_backward_bounds text offset) (Nat.min_le_right _ _)
  · exact (word_forward_bounds text offset).2

theorem word_navigation_clamps : LeanEditSpec.word_navigation_clamps := by
  intro text offset forward
  simp [wordBoundary, wordBoundaryBy, String.length_toList, Nat.min_assoc]

theorem word_navigation_safety : LeanEditSpec.word_navigation_safety := by
  unfold LeanEditSpec.word_navigation_safety
  exact ⟨word_navigation_bounded, word_forward_bounds, word_backward_bounds, word_navigation_clamps⟩

end LeanEditProofs
