# 0006 — User config is its own repo; the state repo is machine-local and vendors applied config

- **Status:** accepted
- **Date:** 2026-07-09
- **Revises:** the initial Q4 placement of the config tree inside the state repo.

## Context

The state repo is machine-local by nature: receipts pin artifacts on *this*
disk, delegated manifests describe *this* machine's package managers,
snapshots baseline *this* machine's deployed files. None of that belongs in
a repo a user pushes to GitHub and clones onto a fresh laptop — yet the
config tree (Elixir modules + verbatim dotfile sources) is exactly what users
want to share, version publicly, and deploy to new machines.

Pushing the state repo with per-machine branches was considered and
rejected: generation histories from two machines have no meaningful merge,
and manifests leak machine details.

## Decision

- **Config repo** — user-owned git repo holding the config tree (Elixir
  modules, verbatim dotfile sources, `hosts/` modules). Lives wherever the
  user likes (`~/.config/flex` default). flex is git-aware of it when it is
  a repo (clone on bootstrap, ahead/behind reporting) and degrades
  gracefully to treating it as a plain directory when it isn't.
- **State repo** — never leaves the machine. At each apply, flex **vendors
  the exact evaluated config bytes plus the config repo's commit hash into
  the generation commit**, so every generation is self-contained and
  rollback-able even if the config repo moves on or disappears.
- **Bootstrap flow** on a fresh machine:
  `curl | sh` (self-contained flex, inits empty state repo + store) →
  `flex bootstrap <git-url> [--host X]` → clone, evaluate (host module
  auto-picked by hostname), show full plan, apply → generation 1 with the
  config commit pinned.
- **Absorb direction:** verbatim-dotfile absorb writes back to the config
  repo's *working tree*; committing there is the user's act (`--commit` as
  convenience). The state repo's snapshot updates as part of the same
  absorb's generation.
- **Missing delegate managers:** apply never auto-installs a `:tracked`
  manager. If e.g. brew is absent, apply informs the user, offers to skip
  the affected subset and apply everything else, and reports skipped items
  as unapplied in `flex status`.

## Consequences

- Clean separation of concerns: the config repo is the user's editing and
  sharing space (their history); the state repo is the machine's journal
  (what was applied here, when).
- `flex status` can report "config repo is N commits ahead of the last
  applied generation" — config/machine divergence becomes visible state.
- Vendoring costs one text copy per apply; git blob dedup makes repeated
  applies of unchanged config nearly free.
- Host management (`hosts/` convention, hostname detection, overrides)
  becomes a first-class config-API concern, designed in the config-core
  explore.
