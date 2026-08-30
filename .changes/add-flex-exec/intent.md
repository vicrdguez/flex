# Add flex exec

## Why
After `add-github-install` (#6), a tool is stored and receipted but there is no way to run it — the store proves nothing until its binaries execute. `flex exec` is the explicit activation path (ADR 0002): one BEAM start per invocation, no profiles, no shell integration.

## What
`flex exec <bin> [args...]`: look the binary name up across all receipts' `bins` maps, run the artifact's executable with the given arguments — its containing directory prepended to PATH so sibling executables resolve — stream its stdout, pass its stderr through, and exit with the child's exit status.

## Scope
- `flex exec <bin> [args...]` in the escript CLI; everything after the bin name is passed to the child verbatim (an `--` separator is accepted and skipped so child flags never collide with flex's)
- Lookup: walk all receipts, collect `bins` entries matching the name; exactly one → run it
- Zero matches → error naming the bin, listing the installed bin names (if any), and suggesting `flex install`; nonzero exit
- More than one match → error listing the providing coordinates; nonzero exit
- Child environment: parent env with the executable's containing directory prepended to PATH; working directory preserved
- Child stdout is streamed to flex's stdout as produced; stderr passes through to the terminal; the child's exit status becomes flex's exit status
- `flex exec` with no bin name is a usage error
- Docs note (capability doc): stdin is not forwarded and full-TTY interactive programs are out of exec's lane in this slice — `flex shell` (roadmap item 4) is the home for interactive sessions; exec is documented as unsuitable for tight loops (ADR 0002)

## Out of Scope
- stdin forwarding, PTY allocation, interactive/TTY programs
- Profiles, `hook-env`, `flex shell`, direnv (roadmap item 4)
- Running a bin at a version other than the receipted one
- A `--from <coordinate>` disambiguation flag (add when a real collision bites)

## Definition of Done
- [ ] `flex exec` runs a receipted binary with its arguments and exits with the child's exit status
- [ ] Child stdout reaches flex's stdout
- [ ] A sibling executable in the same artifact directory is invocable by bare name from the child (PATH prepend)
- [ ] The child sees the parent environment and the preserved working directory
- [ ] An unknown bin fails, names it, lists installed bins, and suggests `flex install`
- [ ] A bin provided by two receipts fails listing both coordinates
- [ ] A missing bin argument is a usage error

## Manual verification
- [ ] `flex install sharkdp/fd` on a real network, then `flex exec fd --version` prints fd's version and `echo $?` is 0
