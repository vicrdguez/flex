# Add GitHub install — Plan

## Approach
One vertical path: `Flex.CLI` parses argv and delegates to an install orchestration that composes four collaborators — `Flex.Backend.GitHub` (resolve a coordinate to a `Flex.Pkg`), the HTTP transport (download), extraction + executable discovery (staging), `Flex.Store.put/4` (existing, #3), and `Flex.State` (receipt + commit). Internal organization of download/extract/discovery is the implementer's; the seams named below are not.

Read before coding: `CONTEXT.md`, ADR 0001 (store contract), ADR 0002 (why escript-per-invocation is fine), ADR 0003 (backends are definition sources). `Flex.Store` (`flex/lib/flex/store.ex`) is the style reference: deep module, plain functions, no processes.

## Implementation decisions
The implementer MUST NOT relitigate these:

- **Roots**: root dir = `System.get_env("FLEX_HOME")` defaulting to `~/.flex`; store at `<root>/store`, state repo at `<root>/state`. Downloads/extraction use a unique temp dir under the OS tmp dir, cleaned up on exit.
- **Git**: all state-repo operations shell out to system `git` via `System.cmd("git", ["-C", state_dir | args])`. Init is `git init -b main`, lazy and idempotent (safe to call when the repo exists). Commits pass `-c user.name=flex -c user.email=flex@local` so unconfigured machines and CI work. Commit = `git add -A` + `git commit -m "install <owner>/<repo> <version>"` — one commit per successful install, nothing else in the message (no trailers).
- **HTTP**: one thin module wrapping `:httpc` with `ssl` opts `verify: :verify_peer`, `cacerts: :public_key.cacerts_get()`, SNI, and a `User-Agent: flex` header (GitHub requires one). Transport contract, injected via `Application.get_env(:flex, :http_client, Flex.Http)`:
  - `get_json(url, headers) :: {:ok, term()} | {:error, {:http, status, body}} | {:error, term()}` (decode with stdlib `JSON`)
  - `download(url, dest_path, headers) :: :ok | {:error, term()}` (follows redirects; streams to file)
  Tests replace the module via the app env; no test performs network I/O.
- **Resolution**: no version → `GET /repos/{o}/{r}/releases/latest`. Explicit `@v` → `GET /repos/{o}/{r}/releases/tags/{v}`, on 404 retry `tags/v{v}`. Receipt `tag` = tag verbatim; `version` = tag minus one leading `v` when the remainder starts with a digit, else the tag verbatim. Version and repo name must match ADR 0001's `[A-Za-z0-9._+-]+` (store naming) — violation is an install error, not a normalization.
- **Asset selection** (pinned algorithm, all matching case-insensitive on filename):
  1. Exclude assets whose name ends with `.sha256`, `.sha512`, `.sha1`, `.md5`, `.asc`, `.sig`, `.minisig`, `.pem`, `.pub`, `.sbom`, `.txt`, `.json`, `.yml`, `.yaml`, `.md`, or `.intoto.jsonl`.
  2. Keep assets matching the current OS: darwin → contains `darwin`, `macos`, `mac-os`, `osx`, or `apple`; linux → contains `linux`.
  3. Of those, keep assets matching the current arch: arm64 → `arm64`/`aarch64`; amd64 → `amd64`/`x86_64`/`x64`. If step 2 was non-empty and step 3 empties it, fall back to step-2 assets containing `universal`.
  4. One left → selected. Several → keep those with the best archive extension present, in order `.tar.gz`/`.tgz` > `.tar.xz` > `.tar.bz2` > `.tar.zst` > `.zip`; exactly one left → selected, else `{:error, :ambiguous, names}`. Zero after any step → `{:error, :no_match, all_release_asset_names}`.
  5. In this slice the selected asset must have a tar-family or `.zip` extension; anything else errors as unsupported (bare binaries arrive in `add-install-ergonomics`).
- **Platform detection**: derive `{os, arch}` from `:erlang.system_info(:system_architecture)` once, in one function.
- **Extraction**: tar family → `System.cmd("tar", ["-xf", archive, "-C", dest])` (bsdtar/GNU tar auto-detect compression); `.zip` → `System.cmd("unzip", ["-q", archive, "-d", dest])`.
- **Discovery before store**: executable discovery runs on the extracted staging tree, before `Store.put`. Executable = regular file with any execute bit. `bins` key = basename, value = path relative to the artifact root; duplicate basenames keep the shallowest path, ties broken lexicographically. Zero executables aborts the install — nothing is stored, written, or committed.
- **Store call**: `Flex.Store.put(store_root, extracted_dir, repo_name, version)`; the returned hash is the receipt's `artifact` value. No store path in the receipt — locations derive from the Store.
- **Receipt**: written with `inspect(map, pretty: true, limit: :infinity)` + trailing newline at `state/receipts/github/<owner>/<repo>.exs`. Keys exactly `source, version, tag, artifact, asset, bins` — atoms; values strings (`bins` a string→string map). Read via `Code.string_to_quoted/1` and a literal lift that accepts only data literals; **never** `Code.eval_*`.
- **Order of operations**: resolve → select → check "already installed" (receipt exists → error, before any download) → download → extract → discover → `Store.put` → write receipt → commit. Any failure exits nonzero with a stderr message and leaves no receipt/commit.
- **CLI**: `OptionParser` in strict mode; unknown command or bad coordinate prints usage to stderr, exit 1. Success exit 0. Exit via `System.halt/1` confined to `main/1` so everything below stays testable as functions.

### Module shapes & seams

#### [NEW] Flex.CLI
```elixir
def main(argv)                # escript entry; parses, dispatches, halts
```
Seam for all end-to-end scenarios (with `FLEX_HOME` + fake transport). Keep it thin: parse + dispatch + render errors to stderr.

#### [NEW] Flex.Pkg
```elixir
defstruct [:source, :name, :version, :tag, :asset_name, :asset_url]
```
Data only — the resolved-package structure of ADR 0003. No behaviour; the aqua adapter (item 7) forces one later.

#### [NEW] Flex.Backend.GitHub
```elixir
@spec resolve(coordinate :: String.t(), version :: String.t() | nil) ::
        {:ok, Flex.Pkg.t()} | {:error, term()}
```
Pure resolution + selection over the injected transport. Its own test seam (canned JSON; the Scenario Outline table lives here). Selection helper may be a public function of this module for table tests.

#### [NEW] Flex.State
```elixir
@spec init(state_dir) :: :ok | {:error, term()}          # lazy, idempotent
@spec write_receipt(state_dir, receipt_map) :: :ok       # path derived from receipt.source
@spec read_receipt(state_dir, source) :: {:ok, map()} | :error
@spec commit(state_dir, message) :: :ok | {:error, term()}
```
Invariants: never evaluates receipt files; all git via `System.cmd`. Tested against real git in tmp dirs.

#### [NEW] Flex.Http
Implements the transport contract above. Not unit-tested against the network; its correctness is covered by manual verification.

#### [MODIFIED] flex/mix.exs
`escript: [main_module: Flex.CLI]`; ensure `:inets`, `:ssl`, `:public_key` in `extra_applications`.

## Sequence
1. `Flex.Pkg` + `Flex.Backend.GitHub` with resolution/selection tests (fake transport)
2. `Flex.State` (init, receipt round-trip, commit) against real git
3. `Flex.Http` + extraction/discovery internals
4. Install orchestration + `Flex.CLI`; end-to-end scenarios
5. Capability doc, `mix format`, `mix compile --warnings-as-errors`
