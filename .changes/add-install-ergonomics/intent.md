# Add install ergonomics

## Why
`add-github-install` (#6) delivers the happy path. Real-world repos immediately hit its edges: quirky asset names the heuristic can't classify, GitHub's 60-requests/hour unauthenticated rate limit, tools shipped as bare binaries, and the wish to install several tools in one command. Each edge currently ends in a dead-end error.

## What
Four ergonomic completions of `flex install`: a `--match <substring>` escape hatch for asset selection, `GITHUB_TOKEN`/`GH_TOKEN` support with rate-limit guidance, bare-binary (non-archive) assets wrapped as single-file artifacts, and multi-coordinate invocations with one commit per success and honest partial failure.

## Scope
- `--match <substring>`: case-insensitive filename filter over the release's candidate assets (post-exclusion). Exactly one candidate contains the substring → it is selected directly, bypassing OS/arch classification (the true escape hatch). Several → the normal heuristic continues on that subset. Zero → error listing the candidates. The receipt still records the concrete resolved asset, never the substring
- `--match` with more than one coordinate in the same invocation is a usage error
- `GITHUB_TOKEN`, then `GH_TOKEN`, from the environment: when set, API requests carry `Authorization: Bearer <token>`
- HTTP 403/429 from the GitHub API produces an error mentioning `GITHUB_TOKEN` as the remedy
- Bare-binary assets: a selected asset with no archive extension is treated as a bare binary — staged as a single file named after the repo at the artifact root, execute bit set, `bins` mapping the repo name to itself. This replaces #6's "unsupported asset type" error
- `flex install <c1> <c2> …`: coordinates processed sequentially in argv order; each success is its own receipt + `install …` commit; a failure does not stop later coordinates; the command exits nonzero if any coordinate failed, with a per-coordinate summary on stderr

## Out of Scope
- Re-install/upgrade semantics (`add-reinstall-semantics`)
- `flex exec` (`add-flex-exec`)
- Reading tokens from the gh CLI or any credential store
- Interactive asset pickers
- Per-coordinate `--match` syntax for multi-tool invocations

## Definition of Done
- [ ] `--match` selecting a unique candidate installs an asset the heuristic alone could not classify
- [ ] `--match` narrowing several candidates lets the normal heuristic finish on the subset
- [ ] `--match` with no matching candidate fails listing the candidates
- [ ] `--match` with multiple coordinates is a usage error
- [ ] With `GITHUB_TOKEN` set, API requests carry the Authorization header
- [ ] With only `GH_TOKEN` set it is used; with both set `GITHUB_TOKEN` wins
- [ ] A 403 from the API produces an error mentioning `GITHUB_TOKEN`
- [ ] A bare-binary asset installs as a single-file artifact with the execute bit and a self-referential `bins` entry
- [ ] Multiple coordinates install in order with one commit each
- [ ] A failing coordinate leaves earlier and later successes committed; the exit is nonzero with a per-coordinate summary

## Manual verification
- [ ] None
