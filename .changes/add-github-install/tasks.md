# Tasks — add-github-install

## Behavioral
- [ ] B1  Install with explicit version stores artifact, receipt, and commit → behavior.md §1
- [ ] B2  Install without version resolves the latest release → behavior.md §2
- [ ] B3  Literal non-semver tag resolves verbatim → behavior.md §3
- [ ] B4  First install initializes the state repo lazily → behavior.md §4
- [ ] B5  Each install is one commit with the pinned message → behavior.md §5
- [ ] B6  Zip asset installs end to end → behavior.md §6
- [ ] B7  Unknown version fails naming coordinate and version → behavior.md §7
- [ ] B8  Ambiguous assets fail listing candidates → behavior.md §8
- [ ] B9  No matching asset fails listing all assets → behavior.md §9
- [ ] B10 Artifact with no executables fails the install → behavior.md §10
- [ ] B11 Already-receipted coordinate is rejected → behavior.md §11
- [ ] B12 Malformed coordinate is a usage error → behavior.md §12
- [ ] B13 v-prefix fallback issues a second tag request → behavior.md §13
- [ ] B14 Asset selection outline (darwin/arm64 table) → behavior.md §14

## Chores
- [ ] C1  escript config + `extra_applications` (`:inets`, `:ssl`, `:public_key`) in mix.exs
- [ ] C2  `Flex.Http` transport module (real `:httpc` implementation)

## Docs
- [ ] D1  Create docs/capabilities/install-a-tool.md (CAPABILITIES-FORMAT)
