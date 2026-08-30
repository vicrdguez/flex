# Add local Artifact storage

## Why
flex has a product definition and Mix scaffold but no executable Store behavior. Every later package, Receipt, Profile, rollback, and integrity capability needs one trustworthy operation that turns prepared filesystem content into an immutable Artifact.

A first cut of this slice (issue #1, PR #2) was superseded: its frozen plan pinned a publication order macOS/APFS cannot implement. This re-cut pins the Darwin-compatible publication contract up front and inherits the superseded implementation.

## What
Add local Artifact storage through one deep `Flex.Store.put/4` interface. It validates and copies a prepared directory, computes its Git SHA-256 tree identity, and atomically publishes an immutable Artifact whose contents are read-only beneath a permanently owner-only root.

## Scope
- `Flex.Store.put(store_root, source_dir, name, version)` as the sole public Store interface
- Explicit, absolute Store roots created or repaired to `0700`
- Prepared real-directory inputs whose layout is already final
- Non-empty package names and resolved versions matching `[A-Za-z0-9._+-]+`
- Full lowercase Git SHA-256 tree IDs over raw names, file bytes, executable state, directories, empty directories, and symlink targets
- Inclusion of hidden files and VCS metadata
- Preservation of absolute, escaping, and dangling symlinks as links without following them
- Rejection of sockets, FIFOs, device nodes, and non-directory roots
- Independent copies for hard-linked paths
- Metadata normalization: `0444`/`0555` read-only Artifact contents beneath a permanently `0700` Artifact root
- Same-filesystem staging followed by single-rename atomic publication with no post-rename mutation
- Repeated and concurrent idempotency
- Verification of existing Artifacts, lossless permission repair, and explicit corruption errors
- Tagged success and failure results
- ExUnit verification through `Flex.Store.put/4`, with Git used only as an independent test oracle

## Out of Scope
- Downloading, GitHub releases, archive extraction, or wrapping a bare file
- State repo initialization, Receipts, Generations, rollback, or garbage collection
- Cleanup of staging directories left by a killed VM
- Removal of stray entries later introduced into a published Artifact root; the resulting hash mismatch is reported as corruption (ADR 0001)
- CLI commands, `flex install`, `flex exec`, Profiles, or activation
- Deduplicating identical content requested under different names or versions
- Pinning content reached through external symlinks
- Preserving ownership, timestamps, ACLs, xattrs, sparse allocation, or hard-link relationships
- A general Git implementation, temporary Git object databases, libgit2, EGit, or Jujutsu as a runtime dependency

## Definition of Done
- [ ] A prepared directory is published at an absolute `<tree-hash>-<name>-<version>` path with a Git-compatible SHA-256 identity and exact represented contents.
- [ ] The Store root and each Artifact root are `0700`, Artifact contents are read-only (`0555` directories and executable files, `0444` other files), nothing is mutated after the publishing rename, the source remains unchanged, and empty directories participate in identity.
- [ ] Invalid roots, names, versions, and unsupported filesystem entries return stable tagged errors without publishing an Artifact.
- [ ] Repeated and concurrent puts of the same input return the same Artifact without duplicates.
- [ ] Identical content requested under different names or versions produces separate paths with the same tree hash.
- [ ] Permission drift is repaired to the pinned profile when existing content remains valid.
- [ ] Existing content corruption is reported and is never silently replaced.
- [ ] Generated placeholder behavior and the empty supervisor are removed; formatting, warning-free compilation, and tests pass without external dependencies.
- [ ] `docs/capabilities/artifact-storage.md` records the delivered behavior.
