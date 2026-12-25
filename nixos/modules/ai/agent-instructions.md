## Code
Priority: correctness > simplicity/readability > DRY (still avoid duplicating coupled logic/data).

- Guard clauses, early returns, control-flow nesting ≤3.
- One job per function; top-level reads as steps (separate I/O, parsing, logic).
- Explicit I/O, plain data, language idioms; no clever one-liners or long pipelines.
- Single definition for coupled values/contracts; extract helper at 3rd use, no speculative flags.
- Default to plain functions; class/interface/pattern only for a framework, test seam, or ≥2 implementations after this change.
- Validate at boundaries (files, env, HTTP); trust internals.
- Never mask errors (`catch {}`, `|| true`, silent fallbacks); justify exceptions. No secrets in logs.
- Comments explain why, not what. Never override defaults without a strict need; justify every override.

## Repository
- Search before adding functions/constants; neighboring conventions override style here.
- Change only what is asked, updating affected docs/comments; flag stale leftovers and propose extras.
- Verify unfamiliar or version-sensitive options, CLI flags, and API signatures before use; do not guess.
- After compaction, verify unconfirmed edits by reading only the target file and `git status --short`.
- Separate verified facts from proposals. Review diff (drop dead code, empty wrappers); never weaken tests; note unverified items.
- Delegate codebase search and multi-file reading to `explore` when available (run independent read-only searches in parallel, up to 2–3 at once).