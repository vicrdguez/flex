# 0003 — Backends are definition sources; flex owns the install pipeline

- **Status:** accepted
- **Date:** 2026-07-09

## Context

flex must not launch with an empty registry. mise's coverage comes from
federated "backends" (asdf plugins, aqua registry, ubi/GitHub releases), but
in mise/asdf those backends are *installers* — each one fetches and lays down
files its own way, so guarantees vary per backend.

flex's store guarantees (content hashing, receipts, generations, GC) only
hold if every artifact passes through one pipeline.

## Decision

A **Backend** is a *definition source*, never an installer. Whatever the
source — a flex-native Elixir package definition, an aqua registry YAML
entry, a GitHub-releases (ubi-style) heuristic — it resolves to the same
internal package structure: name, version resolution, per-platform fetch
spec, layout. flex's own engine then runs fetch → hash → store → link
identically for all of them.

Scope decisions:

- **v0 backends:** GitHub-releases (ubi-style) first, then an aqua registry
  adapter (pure-data YAML parsing). Together they cover the bulk of modern
  dev tools.
- **asdf plugin protocol: out of scope.** Arbitrary shell-script plugins are
  the jankiest layer and would smuggle an "installer" back into the model.
- **Long-term:** incrementally translate aqua definitions into flex-native
  Elixir packages; aqua is a bridge, not a destination.
- Native definitions live in a registry that is itself a git repo
  (flexpkgs-style), cloned/updated by flex — forkable and overridable.

## Consequences

- Every package — regardless of source — gets full store guarantees with no
  special-casing; backend quality differences are confined to definition
  quality, not install behavior.
- flex reimplements asset-selection logic (OS/arch matching, extraction)
  instead of borrowing installers; that cost is paid once, in one engine.
- Tools whose only distribution is an asdf plugin are unavailable until a
  native definition (or the delegation pillar) covers them.
- mise-the-binary may appear later as one *delegated package manager*, but
  never as a foundation backend.
