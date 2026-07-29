# 0001 — Hybrid Store: git state repo + plain content-addressed artifact store

- **Status:** accepted
- **Date:** 2026-07-08
- **Amended:** 2026-07-29

## Context

flex needs a Store that (a) content-addresses everything it manages, (b) gives
history/rollback/drift-detection, and (c) stays understandable to ordinary git
users. The obvious extremes both fail:

- **Everything in git** (artifacts as committed trees): git objects are
  zlib-compressed, so executable artifacts must also exist as checkouts —
  ~2× disk per toolchain; repacking multi-GB binary stores is slow; `git gc`
  becomes package GC.
- **No git at all** (mise-style dirs + lockfile): simple, but history,
  rollback, and drift-diffing must be rebuilt by hand — exactly the machinery
  git provides for free.

A second axis: Nix store paths are *input-addressed* (hash of the recipe),
which is a root cause of Nix's rigidity. Git's native model is
*output-addressed* (hash of the content itself).

## Decision

Split the Store into two layers:

1. **State repo** (`~/.flex/state/`, a real git repo): receipts/lockfile,
   profiles, dotfiles, package definitions — everything human-meaningful and
   textual. Every `flex apply` is a commit. History, generations, rollback,
   and drift detection are git features, not flex code.
2. **Artifact store** (`~/.flex/store/`, plain directories): each artifact
   lives at `<hash>-<name>-<version>/`, where `<hash>` is the full lowercase
   **Git SHA-256 tree object ID of the artifact's contents**. Binaries stay
   uncompressed and directly executable. The state repo pins these hashes in
   receipts; integrity checking is re-hash-and-compare.

Artifacts are **output-addressed** (content hash), not input-addressed.

### Initial artifact materialization contract

The Store accepts a prepared, real directory whose layout is already final;
fetching, archive extraction, and wrapping a bare file are upstream concerns.
Package names and resolved versions must be non-empty and match
`[A-Za-z0-9._+-]+`; an upstream layer owns any normalization ever required.
The readable suffix is opaque and never parsed as state.

Artifact identity follows Git's filesystem model: raw path bytes, regular-file
bytes, any executable bit, directory structure (including explicit empty
subtrees), and symlink target text. Hidden entries and VCS metadata are ordinary
content. Absolute, escaping, and dangling symlinks are allowed because flex pins
the link, not external reality. Sockets, FIFOs, and device nodes are rejected;
hard-link relationships, ownership, timestamps, ACLs, xattrs, and
non-executable permission bits are not represented.

Materialization copies into a unique `0700` directory under
`<store>/.staging/`, validates and hashes that copy, normalizes its contents to
`0444` or `0555`, then atomically renames it into place. The Store root is
`0700`. Repeated and concurrent writes are idempotent: an existing destination
is re-hashed, writable modes are repaired, and content corruption is reported
without replacement. A hard crash may leave a hidden staging directory for a
future GC pass, but never exposes a partial Artifact.

flex encodes Git SHA-256 blob and tree objects directly with OTP's cryptography
support and verifies compatibility against Git in tests. It does not create a
temporary Git object database or depend on libgit2: both would add filtering,
compression, native-build, or packaging behavior that the Store does not need.

## Consequences

- `git log` on the state repo *is* the machine's change history; rollback of
  state is `git checkout`/`revert`. Artifacts are immutable in the CAS, so
  rolling back re-links existing artifacts and re-fetches any that were GC'd.
- Artifact GC is flex's job (mark-and-sweep from receipts), not `git gc`.
- Store paths are not predictable before fetching/building (output-addressed).
  flex does not aim for Nix-scale binary substitution, so this is acceptable.
- Two name/version pairs with the same tree hash may materialize duplicate
  directories; deduplication is deferred until real Store usage justifies it.
- Two layers must stay consistent: a receipt without its artifact triggers
  re-fetch; an artifact without a receipt is garbage.
