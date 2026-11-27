# What the specifications say

Each named `def … : Prop` is a statement to prove, with an English description
immediately above it. Its matching theorem is in the same-named file under
`../PROOF/`. `All.lean` presents the groups in the order below. All **51** current
statements are proved; their assumptions and conclusions are preserved from the
previous theorem file.

| Priority | Group | Statements | Why it matters |
| --- | --- | ---: | --- |
| 1 | [File integrity](FileIntegrity.lean) | 10 | Loading, encoding unchanged text and reloading preserve the accepted document and original bytes. |
| 2 | [Save safety](SaveSafety.lean) | 8 | Conflicting saves are rejected before writing unless overwrite is explicit. |
| 3 | [Local-mode privacy](Privacy.lean) | 6 | Shell and Print stop at the export gate; the policy rejects remote-volume metadata. |
| 4 | [Resource safety](Resources.lean) | 12 | Over-budget operations and invalid file metadata are rejected; shell buffers remain bounded. |
| 5 | [Encoding](Encoding.lean) | 4 | Edited output follows the stated BOM and newline-replacement rules. |
| 6 | [Editing correctness](Editing.lean) | 4 | Indentation can be reversed and zero indentation does nothing. |
| 7 | [Navigation safety](Navigation.lean) | 7 | Word movement and slices remain within the stated bounds. |

These are component guarantees. None asserts that disk IO always succeeds, all
edited text round-trips without normalization, the entire application never
crashes, or other software cannot upload saved files. A general “no file writes
without explicit user consent” property is also not established here. Broader
verification goals and trust boundaries are explained in manual Sections 3.2–3.6.

`SaveSafety.lean` contains `expectedBytes`, `saveConflict` and `checkedSave`, the
definitions needed to state save-policy properties. The decomposition statement
connects that specification-level save body to the real function in CODE.
Proof-only lemmas and local proof instances live exclusively in PROOF.

From the repository root, `python3 SRC/BUILD/check_proofs.py` checks the import
boundaries, builds the three layers in order on a fresh import path, checks a
proof for each specification and audits every theorem's logical axioms.
`verification.json` records the resulting statement/proof map and source hashes.
