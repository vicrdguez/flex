# 0002 — Activation: no BEAM in the prompt or exec hot path

- **Status:** accepted
- **Date:** 2026-07-09

## Context

flex is implemented in Elixir. A BEAM release cold-starts in ~150–300 ms
(~100 ms floor when stripped), vs ~5–15 ms for Rust (mise) and ~1–5 ms for
Go (direnv). Two popular activation models put the tool itself in a hot path:

- **mise-style native hook** — runs the tool on *every prompt* to recompute
  the env. 150–300 ms per prompt render is disqualifying.
- **Shims** — run the tool on *every managed-binary exec* to resolve the
  version. Same penalty, per tool invocation.

The only way a BEAM tool survives these paths is a pure-shell cache layer in
front of it — which is a reimplementation of what direnv already is (fast Go
hook + env cache + re-evaluate-on-change).

## Decision

flex never executes on the prompt or per-exec path:

1. **Global profile** = symlink farm (`~/.flex/profiles/<name>/bin` on PATH).
   Zero runtime cost; works in bare shells, cron, CI, GUI apps.
2. **Per-project envs** activate through **direnv** as the supported first-class
   integration: `flex init` scaffolds the `.envrc`; a shipped `use flex`
   helper (~30–50 lines of bash) caches the computed env keyed by the config's
   hash and only invokes flex when stale (the nix-direnv pattern).
3. **Explicit paths**: `flex shell` (subshell) and `flex exec` pay one BEAM
   start per invocation — acceptable interactively, documented as unsuitable
   for tight loops.
4. All of these consume one seam: **`flex hook-env`**, the command that
   computes the environment for a directory.

No shims. No native always-on shell hook. If demand ever justifies a native
hook, it must be the same cached-shell pattern over `flex hook-env` —
additive, and still never BEAM-per-prompt.

## Consequences

- ~1 day of integration work instead of weeks of shell diff/restore
  engineering and its permanent bug tail; direnv owns the shell weirdness.
- The flagship dev-env story starts with "install direnv" — a real product
  cost, softened by `flex init` scaffolding and clear docs.
- Editors/IDEs that bypass shells see the global profile or run via
  `flex exec`; there is deliberately no shim fallback.
- The `flex hook-env` seam is load-bearing: every activation frontend
  (direnv, subshell, exec, future native hook) must go through it.
