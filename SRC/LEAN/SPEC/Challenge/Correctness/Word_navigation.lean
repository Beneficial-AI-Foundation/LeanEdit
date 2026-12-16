import Challenge.Definitions.SPECS_FOR_HUMANS.Correctness.Navigation

namespace LeanEditProofs

/-- When calculating a word move, the result stays within the text: forward results are between the starting point and the end; backward results are between the beginning and the starting point. Endpoints are allowed. A starting point beyond the text is treated as the end. This proves where the result can lie and its direction, not correct recognition of words or actual on-screen movement. -/
theorem word_navigation_safety : LeanEditSpec.word_navigation_safety := sorry

end LeanEditProofs
