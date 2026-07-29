# 0004 — Capability-tiered delegation: contained vs tracked

- **Status:** accepted
- **Date:** 2026-07-09

## Context

flex coordinates other package managers (the "super-package-manager" pillar).
The naive goal — "adopt every delegated install into flex's CAS and hash it" —
fails for managers that own their files: brew kegs are position-dependent
(dylib install-names point into the brew prefix), formulas reference each
other, and brew owns upgrades. Copying kegs into the CAS produces dangling
links and split-brain ownership. Yet other managers (cargo, npm -g, pipx,
uv tool, go install) happily install into a caller-chosen prefix.

## Decision

One `Flex.Delegate` behaviour with two declared capability levels:

- **`:contained`** — the manager accepts a target prefix; flex points it into
  the artifact store. The result is hashed, GC'd, rolled back, and linked
  exactly like a native package.
- **`:tracked`** — the manager owns its world (brew, apt, mas). flex drives
  it declaratively (plan/apply diffs receipts; removal from config applies an
  uninstall) and detects drift, but never touches its files.

The hashing invariant:

> Native and `:contained` receipts pin **what the bytes are** (artifact tree
> hash; verify = re-hash). `:tracked` receipts pin **what the manager
> claimed** (a normalized manifest committed to the state repo, hashed as a
> git blob; verify = re-ask the manager and compare). Same git hashing —
> different object of the promise.

`:tracked` manifests live in the state repo (git's object DB is already a
CAS for text); they never enter the artifact store, and `:tracked` packages
never claim content hashes.

## Consequences

- Full store guarantees are extracted wherever the delegate's design permits,
  and never faked where it doesn't; the guarantee tier is visible in
  `flex status`.
- Rollback for `:tracked` degrades to "re-run the manager," which may not
  restore exact versions (e.g. brew's rolling model) — surfaced honestly.
- Each `:tracked` adapter must implement a **deterministic**
  `capture_manifest` (strip volatile fields, canonical ordering); manifest
  normalization is where false-drift bugs would live.
- The user-facing config API is uniform across tiers
  (`delegate :brew, [...]` / `delegate :cargo, [...]`).
