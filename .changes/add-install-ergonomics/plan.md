# Add install ergonomics — Plan

## Approach
Four contained extensions of the `add-github-install` modules. No new modules and no new seams: `--match` and bare binaries land in `Flex.Backend.GitHub` + the staging internals, tokens in the transport call sites, multi-coordinate handling in the install orchestration loop. Read `.changes/add-github-install/plan.md` (on `main` under `.changes/archive/` once that slice merges) for the pinned base decisions — all still binding.

## Implementation decisions
- **--match placement in the selection algorithm**: applied after the exclusion step (step 1), before OS/arch steps. Exactly one candidate contains the substring (case-insensitive) → selected directly, skipping steps 2–4. Several → steps 2–4 continue on the subset. Zero → `{:error, :no_match_filter, candidates}`. Step 5 (archive check) still applies to whatever is selected, as amended by bare-binary support below.
- **--match arity**: one value, valid only with exactly one coordinate; otherwise a usage error before any network I/O.
- **Tokens**: resolved once per invocation — `System.get_env("GITHUB_TOKEN") || System.get_env("GH_TOKEN")`. When present, `{"authorization", "Bearer " <> token}` is added to API request headers (transport contract is unchanged; headers were already a parameter). Redirect behavior stays whatever `:httpc` does — not our code.
- **Rate-limit detection**: any API response with status 403 or 429 maps to an error whose message names `GITHUB_TOKEN`. No header parsing.
- **Bare binary**: selected asset without a tar-family/`.zip` extension. Staged as `<staging>/<repo_name>` (repo part of the coordinate), mode set executable before `Store.put`, so the Store normalizes it to `0555`. Discovery is trivially `%{repo_name => repo_name}` — but run the ordinary discovery anyway; it must find exactly that file. This replaces the base slice's unsupported-asset error; delete that error path and its test.
- **Multi-coordinate loop**: sequential, argv order, each coordinate a fully independent install (resolve → … → commit). Collect `{coordinate, :ok | {:error, reason}}`; print a per-coordinate summary to stderr when any failed; exit 0 only if all succeeded. The already-installed error from the base slice still applies per coordinate.
- Env-dependent tests set/unset `GITHUB_TOKEN`/`GH_TOKEN` inside the test and restore them on exit; they are the only tests touching the process environment.

### Module shapes & seams

#### [MODIFIED] Flex.Backend.GitHub
`resolve/2` gains the match filter — thread it as an option: `resolve(coordinate, version, match: substring | nil)`. Selection table tests extend the existing outline.

#### [MODIFIED] install orchestration (internal to the base slice's layout)
Loop + summary; bare-binary staging branch next to the extraction branch.

#### [MODIFIED] Flex.CLI
`OptionParser` gains `--match` (string); usage text updated.

## Sequence
1. `--match` in selection + CLI flag (B1–B4)
2. Token resolution + rate-limit mapping (B5–B7)
3. Bare-binary staging branch (B8)
4. Multi-coordinate loop + summary (B9–B10)
5. Update docs/capabilities/install-a-tool.md
