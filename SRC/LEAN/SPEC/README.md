# User promises and supporting specifications

Start in **[SPECS_FOR_HUMANS](SPECS_FOR_HUMANS/)**: its 43 primary specifications
are the guarantees promised to users, with the assumptions stated in each one.
Every description immediately before a primary declaration begins with the exact
marker `/--PRIMARY SPEC`.

**[SECONDARY_SPECS](SECONDARY_SPECS/)** contains 35 supporting specifications:
internal invariants, representation facts, generic gates and bridge contracts.
They are technical support for establishing the primary promises, not extra
promises users need to read. Their descriptions begin `/--SECONDARY SPEC`.
That directory also holds four shared vocabulary definitions in
[Definitions.lean](SECONDARY_SPECS/Definitions.lean); these are not counted among
the 78 specification/proof pairs.

Classification is by purpose, not whether another theorem uses a result: a
user-facing promise stays primary even when it also helps prove another promise.
For example, whole-document indentation recovery is primary; its single-line
lemmas are secondary. Exact save/reload is primary; decoder bookkeeping and
intermediate writer certificates are secondary. Public theorem names do not
imply that their supporting statements are user promises.

All **78** statements retain their exact declarations and have matching proofs
in the same topic file under `../PROOF/`. Proof code stays in PROOF; CODE imports
neither kind of specification. Primary statements may import shared secondary
vocabulary, but neither kind imports project proofs.

| Priority | Topic and user-facing specifications | Primary | Secondary | User promise |
| --- | --- | ---: | ---: | --- |
| 1 | [File integrity](SPECS_FOR_HUMANS/FileIntegrity.lean) | 6 | [11](SECONDARY_SPECS/FileIntegrity.lean) | Exact text and document recovery after successful Save and unchanged, faithful reads. |
| 2 | [Save safety](SPECS_FOR_HUMANS/SaveSafety.lean) | 7 | [1](SECONDARY_SPECS/SaveSafety.lean) | Conflicting saves are refused unless overwrite is explicit. |
| 3 | [Local-mode privacy](SPECS_FOR_HUMANS/Privacy.lean) | 7 | [6](SECONDARY_SPECS/Privacy.lean) | Private clipboard operations and rejection of Shell, Print and remote-volume access. |
| 4 | [File-write privacy](SPECS_FOR_HUMANS/FilePrivacy.lean) | 9 | [4](SECONDARY_SPECS/FilePrivacy.lean) | Write authorization and settings-only preferences, including OFF behavior. |
| 5 | [Resource safety](SPECS_FOR_HUMANS/Resources.lean) | 6 | [6](SECONDARY_SPECS/Resources.lean) | Oversized operations and special files are refused; shell buffers remain bounded. |
| 6 | [Encoding](SPECS_FOR_HUMANS/Encoding.lean) | 3 | [1](SECONDARY_SPECS/Encoding.lean) | Edited output respects the stated BOM and newline encoding rules. |
| 7 | [Editing](SPECS_FOR_HUMANS/Editing.lean) | 2 | [2](SECONDARY_SPECS/Editing.lean) | Whole-document indentation is reversible; zero indentation changes nothing. |
| 8 | [Navigation](SPECS_FOR_HUMANS/Navigation.lean) | 3 | [4](SECONDARY_SPECS/Navigation.lean) | Word navigation stays within the text and respects its direction. |

The save theorem uses successful execution of the real IO save function, then
assumes canonical path resolution and an unchanged filesystem read. It restores
the complete saved `Document`, including exactly the requested text. That record
excludes cursor, undo and window state. Native writes and OS reads remain trusted.

Clipboard and file-write guarantees cover the actual Lean routing and permission
functions. C/Tcl wiring is tested. There is no whole-program effect-trace theorem,
whole-app crash-freedom theorem, or machine-wide guarantee about cloud sync,
swap, crash reports, native dialogs or other software. Turning preferences OFF
stores OFF once using the previous ON authorization, then suppresses later writes.

`SPECS_FOR_HUMANS/All.lean` imports only the user-facing topic catalogue (and its
shared vocabulary). `SECONDARY_SPECS/All.lean` imports the technical catalogue.
The parent `All.lean` collects both for the full verification run.

Run `python3 SRC/BUILD/check_proofs.py` from the repository root. It enforces import
boundaries, builds CODE, SPEC and PROOF on a fresh import path, and audits every
matching theorem's axioms. It also requires each description marker to match its
folder and records each specification's primary/secondary classification. `verification.json` records the inventory and hashes.
