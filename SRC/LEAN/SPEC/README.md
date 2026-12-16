# Specifications by audience and guarantee category

The canonical directory is `SRC/LEAN/SPEC/` (singular). Its top-level folders are
`SPECS_FOR_HUMANS/` and `SECONDARY_SPECS/`. Each contains the same four categories:

| Category | Existing guarantees | Primary | Secondary |
| --- | --- | ---: | ---: |
| [Security](SPECS_FOR_HUMANS/Security/) | Local-mode rejection of Shell, Print and remote-volume file access; supporting export gates. | 2 | 5 |
| [Privacy](SPECS_FOR_HUMANS/Privacy/) | Private clipboard routes, explicit-save authorization, and settings-only preference writes. | 4 | 20 |
| [Stability](SPECS_FOR_HUMANS/Stability/) | Resource admission limits, regular-file checks and bounded shell-output accumulation. | 3 | 11 |
| [Correctness](SPECS_FOR_HUMANS/Correctness/) | Exact save/reload, conflict handling, encoding, editing and navigation. | 9 | 38 |

`SPECS_FOR_HUMANS/` contains **18 user-facing guarantees**;
`SECONDARY_SPECS/` contains **74 supporting contracts**. Their descriptions begin with
`/--PRIMARY SPEC` and `/--SECONDARY SPEC`, respectively. The CSV
[`specs.csv`](../../../specs.csv) lists each primary guarantee
once, alongside its Lean name, with higher-level guarantees first within each topic.
Four shared vocabulary definitions live in
[SECONDARY_SPECS/Correctness/Definitions.lean](SECONDARY_SPECS/Correctness/Definitions.lean)
and are not counted as specification/proof pairs.

## Consolidation without lost guarantees

The former 43 primary statements are now presented as 18 guarantees: 14 merged
propositions and four distinct statements that remain separate. Each merge is an
**exact conjunction** of its component contracts, so all components must hold.
The 39 merged components now live under `SECONDARY_SPECS/`; their original names,
proposition bodies and proofs are preserved. Together with the 35 pre-existing
supporting contracts, they make 74 internal contracts. All **78 original proposition
bodies remain unchanged**, and the 14 conjunctions bring the audit to **92 proofs**.
This reduces repetition in the human catalogue, not the guarantees established.

The merges cover indentation, edited-file formatting, successful save/reload,
unchanged-document recovery, word navigation, save rejection and admission,
private clipboard operations, file-write permissions, preference persistence,
settings content/location, Shell/Print rejection, file admission and shell-output
bounds. Invalid text, an absent input file, remote-volume rejection and the generic
resource gate remain distinct promises.

For example, `word_navigation_safety` combines all three original position bounds.
Forward results lie between the effective starting point and the end; backward
results lie between the beginning and that starting point. Endpoints are included,
and a start beyond the text is treated as its end. This is not a guarantee of
linguistic word recognition or every GUI cursor behavior.

[`catalogue.json`](catalogue.json) records the original proposition fingerprints
and exact merge membership. The checker rejects changed or missing original
contracts, omitted merge components, duplicated coverage, and stale CSV descriptions
or names. Fingerprints exclude comments and whitespace; they protect proposition
bodies, not English wording. English was separately reviewed against the actual
quantifiers, conditions and conclusions, including supplied permissions and metadata.

Proof code stays in `../PROOF/`; CODE imports neither SPEC nor PROOF, and SPEC
imports no project proofs. Each audience folder and each category within it has an
`All.lean` entry point; `SPEC.All` collects both audience folders. Within each audience,
the category imports are ordered Security, Privacy, Stability, Correctness.

## Security: proved gates and broader goals

[ExportPolicy.lean](SPECS_FOR_HUMANS/Security/ExportPolicy.lean) proves that Local
mode rejects the actual Shell and Print entry points before running their bodies,
and that its file-admission policy rejects metadata marked non-local. Native
callers and volume metadata are trusted.

These are not proofs that nobody can connect to the application, or that every
application, runtime, library and OS path is free of network communication. Those
whole-program inbound/outbound isolation goals remain unproved. Shell and Print
can run when Local mode is disabled. Explicitly chosen remote-volume files are
currently rejected in Local mode too; the requested exception would require a
separate policy change. The unfinished requirement "the app won't read" is not
assigned an invented meaning.

## Privacy: authorized writes and settings

[Clipboard.lean](SPECS_FOR_HUMANS/Privacy/Clipboard.lean) covers in-memory clipboard
operations in Local mode. [FilePrivacy.lean](SPECS_FOR_HUMANS/Privacy/FilePrivacy.lean)
covers the real Lean write gates and settings serialization: document writes
require Save authorization; preferences use a fixed path and canonical settings
payload with no document, clipboard, search or path fields.

The current UI calls its export restriction **Local mode**. Preference persistence
has a separate **Save preference file** switch, ON by default. Changing that switch
from ON to OFF stores OFF once using the previous ON authorization, then suppresses
later preference writes. Local mode alone does not turn preference persistence off.
Thus a single "Privacy mode" that also suppresses all preference writes is a
requested policy, not an already-proved behavior. Atomic document saves use a
temporary file beside the destination. Native IO and the complete program's
file/network effect trace are unverified; OS paging, crash reports, cloud sync,
native dialogs and other software are outside these component contracts.

## Stability: bounds, not available-RAM or crash-freedom proofs

[Resources.lean](SPECS_FOR_HUMANS/Stability/Resources.lean) proves that the guarded
IO action is not executed when its declared budget is exceeded, rejects oversized
and non-regular files, and bounds successful shell-output appends. Fixed limits
are admission policies, not measurements or reservations of available RAM.

There is **no proof that every malloc request fits available memory**, or that the
whole application never crashes or writes outside a document's memory. The native
bridge uses malloc/calloc/realloc and checks their failure results, but Lean and
Tcl/Tk also allocate, and allocation failure handling itself can need memory. A
free-memory reading would not reserve that memory against concurrent consumers.
Bounds on content size exclude allocator overhead, copies, runtime/widget state
and unrelated processes. A stronger allocation theorem would require accounting
for all allocations and a trusted reservation/allocator contract. A memory-safety
or crash-freedom proof would additionally need native/runtime/library verification
or explicit trusted assumptions, plus assumptions on OS and hardware behavior.
These gaps are not hidden behind a theorem that assumes its own desired result.

## Correctness: successful save and unchanged reload

[FileIntegrity.lean](SPECS_FOR_HUMANS/Correctness/FileIntegrity.lean) connects the
real save and open operations: after a successful Save, a later open that resolves
to the same canonical path and faithfully reads the unchanged saved bytes returns
the entire saved `Document`, including exactly the text supplied to Save, original
bytes, BOM and newline metadata. Cursor, undo and window state are not part of
`Document`. Native writes and OS reads remain trusted; disk failures or intervening
changes do not satisfy the theorem's assumptions.

Other topics are [SaveSafety](SPECS_FOR_HUMANS/Correctness/SaveSafety.lean),
[Encoding](SPECS_FOR_HUMANS/Correctness/Encoding.lean),
[Editing](SPECS_FOR_HUMANS/Correctness/Editing.lean) and
[Navigation](SPECS_FOR_HUMANS/Correctness/Navigation.lean).

## Verification

Run `python3 rebuild.py` from the repository root for the complete workflow; use
`--stage-only` when process inspection is unavailable. The proof check can also be
run with `python3 SRC/BUILD/check_proofs.py`. It builds CODE, SPEC and PROOF on a
fresh import path, enforces the four categories and description markers, checks
that all modules are reachable, checks preserved contracts and merge coverage, and audits every matching theorem's axioms.
`verification.json` records category and primary/secondary counts, the inventory,
and source fingerprints. Runtime behavior is unchanged by this specification consolidation.
