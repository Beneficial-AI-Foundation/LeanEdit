# What the specifications say

Each named `def … : Prop` is a statement to prove, with a brief English explanation
immediately above it. Its matching theorem is in the same-named file in `../PROOF/`.
All **78** statements are proved, including the original 51 unchanged statements.

| Priority | Group | Statements | Why it matters |
| --- | --- | ---: | --- |
| 1 | [File integrity](FileIntegrity.lean) | 17 | A successful save reloads exactly when the same saved bytes are read; unchanged loaded bytes are also preserved. |
| 2 | [Save safety](SaveSafety.lean) | 8 | Conflicting saves fail before writing unless overwrite is explicit. |
| 3 | [Local-mode privacy](Privacy.lean) | 13 | Clipboard actions use private memory; Shell/Print and remote volumes are refused. |
| 4 | [File-write privacy](FilePrivacy.lean) | 13 | Only authorized document/preferences writes pass; OFF suppresses persistence; preferences have a fixed path and canonical settings format. |
| 5 | [Resource safety](Resources.lean) | 12 | Budget and file-admission checks reject oversized operations; shell buffers stay bounded. |
| 6 | [Encoding](Encoding.lean) | 4 | BOM and newline encoding obey their stated rules. |
| 7 | [Editing correctness](Editing.lean) | 4 | Indentation can be reversed; zero indentation does nothing. |
| 8 | [Navigation safety](Navigation.lean) | 7 | Word movement and slices stay within their stated bounds. |

The save theorem uses successful execution of the real IO save function, then
assumes canonical path resolution and an unchanged filesystem read. It restores
the complete saved `Document`, including exactly the requested text. That record
excludes cursor, undo and window state. Native writes and OS reads remain trusted.

Clipboard and file-write guarantees cover the actual Lean routing and permission
functions. C/Tcl wiring is tested. There is no whole-program effect-trace theorem,
whole-app crash-freedom theorem, or machine-wide guarantee about cloud sync,
swap, crash reports, native dialogs or other software. Turning preferences OFF
stores OFF once using the previous ON authorization, then suppresses later writes.

`SaveSafety.lean` names the expected-byte/conflict rules and aliases the actual
save body. `FileIntegrity.lean` defines successful IO observation for its save
postconditions. Proof-only helpers live exclusively in PROOF.

Run `python3 SRC/BUILD/check_proofs.py` from the repository root. It enforces import
boundaries, builds CODE, SPEC and PROOF on a fresh import path, and audits every
matching theorem's axioms. `verification.json` records the inventory and hashes.
