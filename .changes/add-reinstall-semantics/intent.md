# Add reinstall semantics

## Why
`add-github-install` (#6) conservatively rejects any re-install of a receipted coordinate. That punishes the honest cases: retrying after a network blip, restoring an artifact the store lost (future GC, manual deletion), and moving to a new version. Re-running install must be safe, meaningful, and truthful about what the receipt pins.

## What
Version-driven idempotent semantics for `flex install` on an already-receipted coordinate: same version with an intact artifact is a no-op; a missing or corrupt artifact is repaired by re-fetching and verifying against the receipt's pinned hash (loud failure on mismatch — upstream re-tagging is never absorbed silently); a different resolved version replaces the receipt as a new Generation. This slice replaces #6's blanket "already installed" error.

## Scope
- Expose the Store's tree hashing as `Flex.Store.hash/1` (pure hash of a prepared or stored directory, no publication) for pin verification
- Same resolved version + store directory present and hashing to the receipt's `artifact` → "already installed" notice, exit 0, no commit, receipt untouched
- Same resolved version + store directory missing → re-fetch, extract, verify the staged tree hashes to the pinned `artifact`, publish via `Store.put`, exit 0, no commit (the receipt never changed)
- Same resolved version + store directory present but hashing differently (corrupt) → re-fetch and verify the staged tree against the pin; on match, remove the corrupt directory and publish the fresh copy, exit 0; the corrupt directory is only ever removed after a verified replacement is staged
- Re-fetched content that does not hash to the pin → error naming the pinned and actual hashes; no store change, no receipt change, no commit, nonzero exit
- Different resolved version (explicit `@v` or `latest` having moved) → normal install: new artifact stored, receipt overwritten with the new `version, tag, artifact, asset, bins`, one commit `install <owner>/<repo> <new-version>`; the previous artifact directory stays in the store (rollback/GC territory)
- Multi-coordinate invocations apply these semantics per coordinate

## Out of Scope
- Uninstall, GC, rollback commands
- `flex status`-style integrity reporting (this slice only checks during install)
- Absorbing upstream re-tags (a mismatch is always an error)
- Targeted junk repair inside artifacts (ADR 0001 defers it)

## Definition of Done
- [ ] Re-installing the same version with an intact artifact exits 0 with an "already installed" notice and no new commit
- [ ] Re-installing the same version with the store directory missing restores it and verifies it against the pinned hash, with no new commit
- [ ] Re-installing the same version over a corrupt store directory replaces it with a verified fresh copy
- [ ] A re-fetch that does not hash to the pin fails naming both hashes and changes nothing
- [ ] Installing a different version replaces the receipt and commits a new Generation, leaving the old artifact directory in place
- [ ] `latest` resolving to a newer version than the receipt behaves as a version change

## Manual verification
- [ ] None
