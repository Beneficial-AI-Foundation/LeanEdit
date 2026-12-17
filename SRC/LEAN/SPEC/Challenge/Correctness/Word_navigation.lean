import Challenge.Definitions.PRIMARY_SPECS.Correctness.Navigation

namespace LeanEditProofs

/-- Word navigation counts characters. It treats a starting offset beyond the text as its end. The result lies between the effective starting point and the end for forward moves, or between the beginning and the effective starting point for backward moves. Both endpoints are allowed. -/
theorem word_navigation_safety : LeanEditSpec.word_navigation_safety := sorry

end LeanEditProofs
