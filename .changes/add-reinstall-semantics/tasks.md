# Tasks — add-reinstall-semantics

## Behavioral
- [ ] B1  Same version intact is a no-op → behavior.md §1
- [ ] B2  Missing artifact is restored and verified → behavior.md §2
- [ ] B3  Corrupt artifact is replaced by a verified copy → behavior.md §3
- [ ] B4  Re-fetch mismatch fails loudly and changes nothing → behavior.md §4
- [ ] B5  Explicit new version replaces the receipt as a new Generation → behavior.md §5
- [ ] B6  latest moving on behaves as a version change → behavior.md §6
- [ ] B7  hash of a stored artifact equals the hash put returned → behavior.md §7

## Chores
- [ ] C1  Delete the base slice's blanket already-installed error path and test (superseded)

## Docs
- [ ] D1  Update docs/capabilities/install-a-tool.md (idempotence, repair, TOFU posture)
