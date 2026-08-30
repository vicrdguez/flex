# Add GitHub install

## Why
flex has an Artifact store (`Flex.Store.put/4`, #3) but no way to put anything real into it. Installing a tool from GitHub releases is the first end-to-end consumer of the CAS: it proves the fetch → hash → store pipeline, creates the state repo, and produces the first receipts and Generations. Without it, flex manages nothing.

## What
`flex install <owner>/<repo>[@version]` as an escript command. It resolves a GitHub release, selects the platform asset with a ubi-style heuristic, downloads and extracts it, discovers its executables, stores the tree as an immutable Artifact, writes a receipt at `receipts/github/<owner>/<repo>.exs` in the state repo, and commits that as a Generation. Receipts are the source of truth for what is installed (config core, roadmap item 3, later re-bases this command as config sugar).

## Scope
- Escript entry point (`Flex.CLI.main/1`); `mix escript.build` produces a `flex` binary
- Coordinate parsing: `owner/repo` with optional `@version`; malformed input is a usage error
- Version resolution against the GitHub releases API: omitted version → the latest non-prerelease, non-draft release; explicit version → the release whose tag is the literal argument or `v` + argument
- Receipts pin the resolved concrete version and the exact tag; `latest` never persists
- Ubi-style asset selection for the current `{os, arch}`: exclusion of checksum/signature/metadata assets, OS and arch synonym matching, archive-extension preference; zero or ambiguous matches fail loudly listing the candidate asset names
- Download over HTTPS via `:httpc` with `verify_peer` and OS trust-store cacerts, behind one thin transport module injectable for tests
- Extraction of tar-family archives via system `tar` and zip via system `unzip`, into a staging directory
- Executable discovery on the extracted tree (executable regular files), pinned into the receipt's `bins` map; zero executables fails the install
- Artifact materialization through the existing `Flex.Store.put/4` — stored as-extracted, faithful upstream tree
- Receipt file per package: textual Elixir map literal with fields `source, version, tag, artifact, asset, bins`, read back via `Code.string_to_quoted` + literal lift, never evaluated
- State repo lazy idempotent auto-init (`git init`) under `$FLEX_HOME/state` on first use
- One git commit per successful install, message `install <owner>/<repo> <version>`; commits carry a fixed flex identity so unconfigured machines work
- `FLEX_HOME` environment override of the `~/.flex` root (store at `$FLEX_HOME/store`, state at `$FLEX_HOME/state`)
- A repeated install of an already-receipted coordinate errors "already installed" (conservative placeholder; real re-install semantics are the `add-reinstall-semantics` slice)
- Failures never leave partial state: no receipt and no commit unless the artifact was stored and discovery succeeded
- Nonzero exit code and stderr message on any failure; 0 on success

## Out of Scope
- `--match` asset override, `GITHUB_TOKEN`/`GH_TOKEN` auth, bare-binary (non-archive) assets, multi-tool invocations — `add-install-ergonomics`
- Idempotent no-op / store repair / version replacement — `add-reinstall-semantics`
- `flex exec` — `add-flex-exec`
- Profiles, symlink farms, PATH activation (roadmap item 4)
- Uninstall, GC, rollback commands
- Upstream checksum verification (trust-on-first-use posture; deferred to lockfile-era hardening)
- Short tool names, registry, aqua definitions (roadmap items 7/11)
- Release/Burrito packaging of the escript

## Definition of Done
- [ ] `flex install owner/repo@<version>` stores the artifact, writes the receipt, and commits — with receipt fields pinned to the resolved release and the `Store.put` hash
- [ ] `flex install owner/repo` resolves the latest non-prerelease release
- [ ] `@1.7.1` resolves a `v1.7.1` tag; receipt records `version: "1.7.1"`, `tag: "v1.7.1"`
- [ ] A literal non-semver tag (e.g. `@jq-1.7.1`) resolves and its verbatim value is the recorded version
- [ ] The first install creates the state repo (dir, git repo, one commit) without any prior setup
- [ ] Each successful install is exactly one commit, message `install <owner>/<repo> <version>`
- [ ] An unknown version fails naming the coordinate and requested version, leaving no trace
- [ ] Ambiguous asset selection fails listing the remaining candidates, leaving no trace
- [ ] No matching asset fails listing all release assets, leaving no trace
- [ ] A `.zip` asset installs end to end
- [ ] Installing an already-receipted coordinate fails with "already installed"
- [ ] An artifact with no executable files fails the install, leaving no receipt or commit
- [ ] A malformed coordinate is a usage error
- [ ] Asset selection excludes checksum/signature/metadata files, matches OS/arch synonyms, prefers archives by pinned extension order, and errors on zero or ambiguous results
- [ ] Explicit-version resolution falls back from the literal tag to the `v`-prefixed tag

## Manual verification
- [ ] On a real network: `flex install sharkdp/fd`, then inspect `$FLEX_HOME/store/<hash>-fd-<ver>/`, `$FLEX_HOME/state/receipts/github/sharkdp/fd.exs`, and `git -C $FLEX_HOME/state log --oneline`
