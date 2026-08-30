# Add reinstall semantics — Plan

## Approach
Replace the base slice's "already installed" guard with a decision made after resolution: compare the resolved version to the existing receipt and branch into no-op / repair / replace. Verification reuses the Store's own tree hashing, exposed as a pure function. Base decisions in `.changes/add-github-install/plan.md` remain binding.

## Implementation decisions
- **`Flex.Store.hash/1`**: `@spec hash(Path.t()) :: {:ok, String.t()} | {:error, term()}` — computes the Git SHA-256 tree hash of a directory using the hashing already inside `Flex.Store`, with the same content rules (ADR 0001), no staging, no publication, no mutation. Works on both staged trees and published artifacts (normalized permissions do not change the tree hash inputs beyond the execute bit, which is preserved).
- **Decision order** (per coordinate, replacing the base guard): resolve → read receipt → if no receipt: base-slice install path. If receipt exists and resolved version ≠ receipt version: full install path, overwriting the receipt (fields `version, tag, artifact, asset, bins` all refreshed) and committing `install <owner>/<repo> <new-version>`; the old store directory is never touched. If resolved version == receipt version: integrity check.
- **Integrity check**: store directory exists and `Store.hash` equals receipt `artifact` → print "already installed", exit 0, no download. Directory missing or hash differs → repair.
- **Repair**: download + extract to staging → `Store.hash(staged)`; if ≠ pinned `artifact` → error naming pinned and actual hashes, nothing modified. If ==: when a corrupt directory exists, `File.rm_rf!` it, then `Store.put` the staged tree. Removal strictly after the verified replacement is fully staged. A crash between removal and publication leaves the missing-artifact state, which this same path recovers on the next run.
- **No commit on no-op or repair**: the receipt never changes in those paths, and empty generations are forbidden (pinned in the explore: no empty commits).
- **Message discipline**: the replacement commit message uses the verb `install` (never `upgrade` — the PRD reserves `flex upgrade` for flex itself).
- Corruption in tests is produced by chmod-ing a stored file writable and editing it (the store normalizes to read-only; tests must force it).

### Module shapes & seams

#### [MODIFIED] Flex.Store
Adds `hash/1` as above. No other change; `put/4` behavior untouched.

#### [MODIFIED] install orchestration
The decision order above. The base slice's "already installed" error path and its test (base B11) are deleted and superseded by these scenarios.

## Sequence
1. `Flex.Store.hash/1` + its scenario
2. No-op and version-replacement branches (B1, B5, B6)
3. Repair branches + mismatch failure (B2–B4)
4. Update docs/capabilities/install-a-tool.md (re-install semantics, TOFU posture)
