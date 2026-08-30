# Tasks — add-flex-exec

## Behavioral
- [ ] B1  Exec runs the bin with args and propagates the exit status → behavior.md §1
- [ ] B2  Argument separator is accepted and skipped → behavior.md §2
- [ ] B3  Sibling executables resolve via PATH → behavior.md §3
- [ ] B4  The child keeps the working directory and environment → behavior.md §4
- [ ] B5  Unknown bin is rejected with guidance → behavior.md §5
- [ ] B6  Ambiguous bin lists the providing coordinates → behavior.md §6
- [ ] B7  Missing bin argument is a usage error → behavior.md §7

## Chores
- [ ] C1  `Flex.State.list_receipts/1` (skip if the base slice already provides it)

## Docs
- [ ] D1  Create docs/capabilities/run-a-tool.md (stdin/TTY limitation, tight-loop note)
