# flex — Product Requirements & Architecture Brief

> Product-level decisions pinned during the 2026-07-08/09 exploration.
> Detailed module design happens per-pillar in dedicated `/loom-explore`
> sessions; this document is their shared foundation.
> Vocabulary: `CONTEXT.md`. Hard decisions: `docs/adr/`.

## 1. What flex is

flex is a CLI tool that unifies three things people currently get from
Nix + nix-darwin + home-manager or mise, without Nix's rigidity:

1. **A package manager** with a content-addressed Store, history, and
   rollback — Artifact identity follows Git's SHA-256 object model; history
   and versioning use git itself.
2. **A machine & dotfile configuration manager** — your setup written in
   pure Elixir, applied declaratively, with dotfiles that stay *editable in
   place* and drift that is detected and reconciled, not forbidden.
3. **A dev-environment manager** — per-project tools + env ("flakes but
   easier"), with a committed lockfile for team reproducibility.

Its unique trait: flex is a **super-package-manager** — it coordinates other
package managers (brew, cargo, npm…) declaratively, extracting as much of its
store guarantees from each as that manager's design permits.

**Positioning:** more principled than mise (real store, history, rollback,
drift control), radically more frictionless than Nix (no purity wall, no
DSL, editable files, escape hatches). Reproducibility is a feature, not a
religion.

## 2. Product principles

- **Frictionless over pure.** Where Nix forbids, flex reconciles. Reality
  (an edited dotfile, a brew upgrade) is *absorbed* into state, not rejected.
- **Honest guarantees.** flex never claims control it doesn't have. Native
  and contained packages pin *what the bytes are*; tracked things pin *what
  the manager/OS claimed*. The guarantee tier is always visible.
- **Git is the engine, not the religion.** Hashing, history, diffing, and
  rollback are git features users already understand. `git log` of the state
  repo *is* your machine's history.
- **Declarative core, fenced escape hatches.** Evaluation is side-effect-free
  and produces a Plan; apply executes the diff. Imperative hooks exist,
  clearly marked, outside the diff engine.
- **No BEAM in hot paths.** flex (Elixir) never executes per-prompt or
  per-exec (ADR 0002). ~200 ms cold starts are paid only at explicit,
  infrequent moments.
- **One vocabulary everywhere.** *Absorb* means "accept reality into state"
  whether it's a dotfile, a brew manifest, or an OS setting. *Restore* is its
  inverse.

## 3. Architecture overview

### 3.1 The Store (ADR 0001)

Two layers under `~/.flex/`:

```
~/.config/flex/               # CONFIG REPO — user-owned, pushed/shared (ADR 0006)
  flex.exs                    #   entrypoint
  hosts/<name>.exs            #   per-host modules (convention TBD in config-core)
  modules/*.exs               #   user's own organization
  dotfiles/                   #   verbatim dotfile sources

~/.flex/                      # machine-local, never pushed
  state/                      # git repo — "the brain" (this machine's journal)
    applied/                  #   vendored config bytes + config commit, per apply
    receipts.exs              #   pins installed packages
    delegated/<mgr>/<pkg>.json#   :tracked manifests (drift baselines)
    snapshots/                #   deployed dotfile bytes (drift baselines)
  store/                      # plain CAS — "the muscle"
    <tree-hash>-<name>-<ver>/ #   immutable artifacts, executable in place
  profiles/<name>/bin/        # symlink farms (materialized)
  sdk/flex_api/               # local API source for editor tooling
```

- **Config repo vs state repo (ADR 0006):** the config repo is the user's
  editing/sharing space; the state repo is the machine's journal. Every
  apply **vendors the exact evaluated config bytes + the config repo's
  commit hash** into the generation, so generations stay self-contained and
  rollback-able even if the config repo moves on. flex is git-aware of the
  config repo (ahead/behind reporting, clone on bootstrap), degrading
  gracefully to a plain directory.
- **State repo:** everything machine-local, human-meaningful and textual.
  Every apply is a commit = a **Generation**; rollback is git. Git's object
  DB doubles as the CAS for text (manifests, snapshots, vendored config).
- **Artifact store:** immutable directories named by the full lowercase
  **Git SHA-256 tree hash of their contents** (computed with Git's object
  encoding, not stored as git objects). **Output-addressed** — content hashes,
  not Nix-style recipe hashes.
- Artifacts are immutable; rollback re-links, re-fetching anything GC'd.
- **GC (default, veto-able):** mark-and-sweep. Roots = receipts reachable
  from the last N generations (default 10) + lockfiles of projects flex has
  activated. Manual `flex gc`; never automatic in v0.

### 3.2 Distribution & config evaluation

- flex ships as a **self-contained BEAM release** (ERTS bundled; `elixir` +
  `compiler` apps included) — `curl | sh`-grade bootstrap; no Elixir
  required on the machine. Single-file packaging (Burrito) vs release tarball
  is an implementation detail.
- Machine config = the **config tree**: plain `.exs` files in the user-owned
  **config repo** (ADR 0006), evaluated at runtime via `Code.require_file`
  with the flex API preloaded. **Evaluation is side-effect-free**; only apply
  touches the system.
- **New-machine bootstrap:** `curl | sh` (self-contained flex; inits empty
  state repo + store) → `flex bootstrap <git-url> [--host X]` → clone config
  repo, evaluate (host module picked by hostname), show the full plan, apply
  → generation 1 with the config commit pinned. Ongoing multi-machine life:
  push config anywhere; other machines' `flex status` shows they're behind;
  pull + `flex apply`.
- Configs cannot pull hex deps in v0 (no Mix in a release) — the flex API
  provides fetch-style helpers instead, Nix-fetcher-style, as needs emerge.
- **Editor DX:** `flex config editor-setup` generates a shim mix project
  (never executed, never read by flex) whose single path dep points at the
  locally materialized `~/.flex/sdk/flex_api` — exact-version LSP
  completion/docs/go-to-def inside `.exs` config. `flex upgrade` refreshes
  the SDK. A published `flex_api` hex package can come later for CI linting.

### 3.3 Plan / apply model

- Evaluating the config tree produces the **Plan** (desired state, pure
  data). flex diffs the Plan against receipts/snapshots and executes only the
  delta; the result is committed as a Generation.
- `flex plan` = dry-run diff. Idempotent applies. Removal from config means
  apply removes/uninstalls.
- **Escape hatches:** `on_apply`-style hooks run during apply, explicitly
  outside the diff engine (home-manager's activation-script analog).

## 4. Pillars

### 4.1 Packages & backends (ADR 0003)

- **A Backend is a definition source, never an installer.** Every source
  resolves to the same package structure (name, version resolution,
  per-platform fetch spec, layout); flex's single engine does
  fetch → hash → store → link.
- **Definition sources, v0:** GitHub-releases backend (ubi-style asset
  selection) first; **aqua registry adapter** (pure-data YAML) second;
  flex-native Elixir definitions from day one as the canonical format;
  **inline definitions** in a project's `flex.exs` (or imported `.exs`),
  shadowing the registry — define a GitHub-only tool in place and add it to
  `tools`.
- **asdf plugin protocol: out of scope** (shell-script installers would
  smuggle the installer model back in).
- **Long-term:** translate aqua definitions into flex-native packages
  incrementally; aqua is a bridge.
- Native definitions live in a **registry that is itself a git repo**
  (flexpkgs-style), cloned/updated, forkable, overridable.

### 4.2 Delegation (ADR 0004)

- One `Flex.Delegate` behaviour, two capability tiers:
  - **`:contained`** (cargo, npm -g, pipx, uv, go install…): manager installs
    into a flex-chosen prefix inside the artifact store → full store
    guarantees, indistinguishable from native downstream.
  - **`:tracked`** (brew, apt, mas…): manager owns its files; flex drives it
    declaratively, pins a **normalized manifest** in the state repo, detects
    drift by re-asking the manager, absorbs or re-applies.
- Uniform config API (`delegate :brew, [...]`); guarantee tier visible in
  `flex status`. `:tracked` rollback honestly degrades to "re-run the
  manager."
- **Missing manager at apply:** flex never auto-installs a delegate's
  manager. If brew is absent, apply says so, offers to skip the affected
  subset and apply everything else (Y/N), and reports skipped items as
  unapplied in `flex status`.
- mise-the-binary could someday be a delegate; never a foundation backend.

### 4.3 Dotfiles & drift (ADR 0005)

- Deployed as **writable copies** — never store symlinks.
- **Verbatim** files (stored as-is; absorb is automatic) vs **rendered**
  files (generated by Elixir; absorb is guided — the source module must
  change). Templates cannot be reverse-rendered; the API makes the split
  explicit.
- Every apply commits the exact deployed bytes as the **snapshot** — the
  uniform drift baseline. Drift check = hash on-disk vs snapshot blob; lazy
  (`flex status`, pre-apply), no daemon, no `$HOME` worktree.
- `flex dots diff` / `absorb` / `restore`; three-way safety when both source
  and deployed file changed.

### 4.4 Dev environments

- `flex.exs` at the project root: **tools + env vars** declared in the same
  side-effect-free Elixir; evaluated to a Plan like everything else.
- **Layered over the global profile** (project tools shadow via PATH
  precedence); hermetic `flex shell --pure` possible later.
- **`flex.lock`**, committed: per tool, resolved version +
  `{os, arch} → artifact hash`, accumulated lazily per platform (mise.lock
  model — the honest scheme for binary-first distribution). Fetch-hash
  mismatch fails apply loudly.
- Artifacts shared in the global CAS across all projects.
- **Tasks: explicitly next iteration** (additive — Plan entries + `flex run`;
  no architectural pressure). **Services: out of scope** (process supervision
  is a different product).

### 4.5 Activation (ADR 0002)

- **Global profile:** symlink farm on PATH — works in bare shells, cron, CI,
  GUI apps, zero runtime cost.
- **Per-project:** first-class **direnv integration** — `flex init`
  scaffolds `.envrc`; a shipped `use flex` bash helper caches the computed
  env keyed by config hash and only invokes flex when stale (nix-direnv
  pattern). Per-prompt cost is direnv's few ms.
- **Explicit:** `flex shell` (subshell), `flex exec` (one-off) — one BEAM
  start each; documented as unsuitable for tight loops.
- Everything consumes one seam: **`flex hook-env`**.
- **No shims. No native always-on hook** (both would put ~200 ms of BEAM
  start in hot paths). A future native hook, if ever, must be the same
  cached-shell pattern over `hook-env`.

### 4.6 OS settings (later pillar)

- User-scoped macOS `defaults` (Dock autohide, key repeat, reduce motion…)
  managed declaratively via the **`:tracked` pattern**: normalized
  `defaults read` manifest as baseline, drift detection, absorb/restore.
  Zero new architecture.
- **Root-owned territory (sudo, `/etc`, launchd daemons): out of scope** —
  a different risk class; revisit only if the product earns a reason.

## 5. Platform scope

- **macOS-first**: developed, tested, and promised on macOS (v0's first user
  runs a Mac; the OS-settings pillar is macOS anyway).
- **Linux designed-in from day one** — per-platform asset selection, paths,
  and the lockfile's `{os, arch}` map are multi-platform in the data model;
  Linux support is a fast-follow milestone (CI + asset edge cases), not a
  redesign.
- **Windows: out of scope.**

## 6. CLI surface (sketch)

```
flex bootstrap <git-url>     # new machine: clone config repo, plan, apply gen 1
flex init                    # scaffold flex.exs / .envrc in a project
flex plan | apply            # dry-run diff | execute + commit generation
flex install <tool>[@ver]    # sugar: edit config + apply (config stays source of truth)
flex status                  # drift: dotfiles, delegates, store integrity
flex dots diff|absorb|restore
flex shell | exec | hook-env # activation seam consumers
flex generations | rollback
flex gc [--keep N]
flex config editor-setup     # LSP shim + local SDK
flex upgrade | doctor
```

Note `flex install` is sugar over config editing — the config tree remains
the single source of truth (no untracked imperative installs).

## 7. Roadmap — proposed Loom changes

Each becomes its own `/loom-explore` → `/loom-propose` → `/loom-apply` cycle:

1. **Artifact store foundation** *(chosen first slice)* — put a prepared local
   directory into the CAS using its Git SHA-256 tree hash; atomic publication,
   immutable permissions, integrity verification, and no network or CLI.
2. **Install a tool** — state repo + receipts + GitHub-releases backend +
   `flex install` + `flex exec`.
3. **Config core** — config-repo discovery + config-tree evaluation → Plan →
   diff → apply → generations (with config vendoring); host management
   (`hosts/` convention, hostname detection); `flex plan/apply/rollback`,
   `flex bootstrap`.
4. **Activation** — `hook-env`, symlink-farm profiles, `flex shell`, direnv
   integration (`use flex` caching helper, `flex init`).
5. **Dev environments** — project `flex.exs`, layering, inline definitions,
   `flex.lock`.
6. **Dotfiles** — verbatim files first (deploy/snapshot/drift/absorb/
   restore), then rendered files.
7. **Aqua adapter** — registry-scale coverage.
8. **Delegation** — `:contained` (cargo/npm/pipx) then `:tracked` (brew).
9. **Editor DX** — SDK materialization + shim generation.
10. **OS settings** — macOS defaults via the tracked pattern.
11. **Registry (flexpkgs)** — native-definition git repo + update flow.

## 8. Explicitly out of scope

- Shims; native always-on shell hook (v0); asdf plugin protocol; config-tree
  hex deps (v0); tasks (v0 — next iteration); services; root-owned system
  config; Windows; Nix-style purity/sandboxed builds; binary cache
  substitution at Nix scale.

## 9. Deferred to per-pillar explores

- Version-resolution syntax and semantics (`"0.13"`, `"~> 1.19"`, `latest`).
- Host-management API (`hosts/` convention, auto-detection, shared vs
  per-host module composition).
- Partial-apply UX when a delegate's manager is missing (skip-subset prompt
  wording, how skipped items surface in status).
- The `Flex.Package` behaviour/struct API shape; build-from-source packages.
- Registry repo layout and update/override mechanics.
- Delegate adapter roster and each `capture_manifest` normalization.
- Dotfiles module API (mapping, per-file modes, rendered templating helpers).
- `use flex` direnv helper details; env-var layering precedence rules.
- Receipts file format; state-repo commit message conventions.
- GC policy tuning (root set, grace periods).
