# Tasks — add-install-ergonomics

## Behavioral
- [ ] B1  Unique --match selects an unclassifiable asset directly → behavior.md §1
- [ ] B2  --match narrows and the heuristic finishes → behavior.md §2
- [ ] B3  --match with no hit fails listing candidates → behavior.md §3
- [ ] B4  --match with several coordinates is a usage error → behavior.md §4
- [ ] B5  GITHUB_TOKEN is sent as Authorization → behavior.md §5
- [ ] B6  GH_TOKEN is the fallback and GITHUB_TOKEN wins → behavior.md §6
- [ ] B7  Rate-limit failure names the remedy → behavior.md §7
- [ ] B8  Non-archive asset installs as a wrapped single file → behavior.md §8
- [ ] B9  Two coordinates install in order with one commit each → behavior.md §9
- [ ] B10 A middle failure spares its neighbors → behavior.md §10

## Chores
- [ ] C1  Remove the base slice's unsupported-asset error path and test (superseded by B8)

## Docs
- [ ] D1  Update docs/capabilities/install-a-tool.md (--match, tokens, bare binaries, multi-tool)
