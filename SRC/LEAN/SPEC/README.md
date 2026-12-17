# Specifications by audience and guarantee category

The canonical directory is `SRC/LEAN/SPEC/` (singular). Its top-level folders are
`SPECS_FOR_HUMANS/` and `SECONDARY_SPECS/`. Each contains the same four categories:

| Category | Existing guarantees | Primary | Secondary |
| --- | --- | ---: | ---: |
| [Security](SPECS_FOR_HUMANS/Security/) | Local-mode rejection of Shell, Print and remote-volume file access; supporting export gates. | 2 | 5 |
| [Privacy](SPECS_FOR_HUMANS/Privacy/) | Private clipboard routes, explicit-save authorization, and settings-only preference writes. | 4 | 22 |
| [Stability](SPECS_FOR_HUMANS/Stability/) | Resource admission limits, regular-file checks and bounded shell-output accumulation. | 3 | 13 |
| [Correctness](SPECS_FOR_HUMANS/Correctness/) | Exact save/reload, conflict handling, encoding, editing and navigation. | 9 | 44 |

`SPECS_FOR_HUMANS/` contains **18 user-facing guarantees**;
`SECONDARY_SPECS/` contains **84 supporting contracts**. Their descriptions begin with
`/--PRIMARY SPEC` and `/--SECONDARY SPEC`, respectively. The CSV
[`specs.csv`](../../../specs.csv) lists each primary guarantee
once, alongside its Lean name, with higher-level guarantees first within each topic.
Four shared vocabulary definitions live in
[SECONDARY_SPECS/Correctness/Definitions.lean](SECONDARY_SPECS/Correctness/Definitions.lean)
and are not counted as specification/proof pairs.

## Contract preservation and certificate review

The 18 primary guarantees comprise 15 exact conjunctions and three standalone
statements. All 78 original proposition bodies are preserved. The
[certificate and specification review](../../DOC/certificate-spec-comparison.tex)
added nine supporting contracts, for a total of 102 specification/proof pairs.

| Review item | Checked change |
| --- | --- |
| C1 | Save preparation succeeds exactly for the encoder output that decodes to the requested text. For a decoded document without edits it returns the exact original bytes and document. |
| C2 | The document decoder succeeds exactly when the bytes after one optional leading UTF-8 BOM are valid. The standard-library rejection theorem supports this guarantee. |
| C3 | Positive indentation prefixes every split line, including trailing empty lines. The edited-file description states when the encoder prepends a BOM. |
| C5 | A start beyond the text gives the same word-navigation result as starting at the end. |
| P1 | The Tcl-facing private clipboard append checks the combined UTF-8 size before updating the in-process buffer. |
| P2 | Enabled preference storage resolves the platform path, prepares its parent directory on Linux, and writes the encoded settings. |
| S1 | File admission is equivalent to the regular-file, volume and size checks on the supplied metadata. |
| S2 | A bounded append succeeds exactly when the combined byte count is within that buffer's limit. Shell uses separate 1 MiB buffers for stdout and stderr. |

[`catalogue.json`](catalogue.json) records original and additional proposition
fingerprints and exact merge membership. The checker rejects changed or missing
contract bodies, omitted or duplicated merge components, and stale CSV descriptions
or names. The VeriApps Challenge under `Challenge/` retains its published statements.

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
from ON to OFF attempts to store OFF using the previous ON authorization. The
current session switches OFF even if that write fails. Subsequent attempts with
OFF skip path lookup and file writes. Local mode has its own independent switch.
The preference path is `~/Library/Preferences/local.productivity.LeanEdit.preferences`
on macOS, `~/.config/leanedit.preferences` on Linux, and `%APPDATA%\LeanEdit.preferences`
on Windows.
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
and source fingerprints.
