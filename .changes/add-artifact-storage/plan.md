# Add local Artifact storage Plan

## Approach
Implement the first Artifact-store tracer bullet as one deep module behind `Flex.Store.put/4`. The module owns validation, copying, Git-compatible identity, immutable permissions, atomic publication, and verification. Tests cross only this seam and observe the returned result and managed filesystem.

Follow ADR 0001. Production code uses only Elixir/OTP filesystem and cryptography facilities. Git is an independent test oracle, never a production hashing dependency.

## Implementation decisions
- The interface is `Flex.Store.put(store_root, source_dir, name, version)`.
- Successful calls return `{:ok, %{tree_hash: lowercase_64_character_hash, path: absolute_path}}`.
- Expected failures return `{:error, reason}` using only these categories:
  - `{:invalid_input, detail}`
  - `{:unsupported_entry, relative_path}`
  - `{:corrupt_artifact, absolute_path}`
  - `{:filesystem, path, posix_reason}`
- `store_root` and `source_dir` are explicit path inputs. Expand the Store root before returning a path; do not read application configuration or `$HOME`.
- Require `source_dir` itself to be a real directory according to `lstat`; do not follow a root symlink. A prepared directory may contain one file at its root, but accepting a bare file is not this module's responsibility.
- Require non-empty UTF-8 names and versions matching `[A-Za-z0-9._+-]+`. Do not encode, sanitize, normalize, or parse them from Store paths.
- Create or repair the Store root and `<store>/.staging/` to `0700`.
- Copy through a unique directory under `.staging`. Walk with `lstat` and never follow symlinks.
- Copy every supported entry, including dotfiles and `.git`. Preserve raw filename bytes, regular-file bytes, the executable classification, directory structure, empty directories, and symlink target bytes.
- Treat any execute bit on a source regular file as executable. Use owner-writable staging modes that preserve this classification, then normalize final regular files to `0444` or `0555` and directories to `0555`.
- Copy hard-linked paths independently. Do not preserve ownership, timestamps, ACLs, xattrs, sparse allocation, or hard-link identity.
- Allow absolute, escaping, and dangling symlinks. Their target bytes are identity; their referents are not.
- Reject sockets, FIFOs, device nodes, and any other entry Git trees cannot represent.
- Compute Git SHA-256 object IDs directly with `:crypto`:
  - blobs hash `"blob " <> decimal_byte_length <> NUL <> bytes`;
  - symlinks are blobs whose bytes are the link target;
  - tree entries use modes `100644`, `100755`, `120000`, and `40000`, raw names, NUL separators, and raw 32-byte child IDs;
  - tree entry ordering matches Git's byte ordering, treating directory names as if suffixed by `/`;
  - empty directories are explicit empty tree entries;
  - trees hash `"tree " <> decimal_serialized_length <> NUL <> serialized_entries`.
- Stream regular-file hashing. Holding one directory's serialized entries as iodata is acceptable; do not add chunking abstractions without measured need.
- Hash the staged copy, not the source, so the published bytes are the hashed bytes.
- Publish only after validation, hashing, and permission normalization by atomically renaming the staged directory to `<hash>-<name>-<version>` within the Store filesystem.
- On a destination race, verify the winner. If its tree hash matches, repair write-bit drift and return success; if content differs, return `{:corrupt_artifact, path}` without replacement.
- A repeated call verifies existing content rather than trusting its pathname. Repair write bits losslessly when the hash matches. Do not repair changed executable classification or bytes.
- Always remove the current call's staging directory after normal success or failure. Leave remnants from a killed VM for future garbage collection; never scan or age-delete other staging directories.
- The same tree hash with different name/version pairs creates separate directories. Do not introduce aliases, hard-link deduplication, or hash-only paths.
- Keep all helpers private inside `Flex.Store`; do not expose a hasher seam or introduce adapters with one implementation.
- Remove `Flex.hello/0`, its doctest, and the empty `Flex.Application` supervisor. Configure `:crypto` as the only required OTP application for this slice; add no Hex dependencies.

### Module shapes & seams

#### [NEW] `Flex.Store`

**Interface**

```elixir
@spec put(Path.t(), Path.t(), String.t(), String.t()) ::
        {:ok, %{tree_hash: String.t(), path: Path.t()}}
        | {:error, reason()}

def put(store_root, source_dir, name, version)
```

**Dependencies**
- Elixir/OTP `File` and `Path`: filesystem implementation
- OTP `:crypto`: SHA-256 implementation
- No adapter seams: none of these dependencies varies in the current capability

**Invariants**
- A published path is complete, read-only, and named by the hash of exactly its represented tree.
- No operation follows symlinks while copying or hashing.
- Expected failures are tagged results and do not publish partial Artifacts.
- Existing content is never trusted solely because its pathname contains a hash.

**Test strategy**
- ExUnit tests call only `Flex.Store.put/4`; private helpers are not tested directly.
- Tests inspect the returned result and the Store filesystem because that filesystem is the module's observable output.
- A temporary `git --object-format=sha256` repository with plumbing commands provides an independent oracle for representative trees.
- Pin the explicit-empty-directory golden tree ID `9fc689a402e1fd0bf84615acc428a0fb714b36fe32941d3846e7460f77e5e8e5` so Git environment changes cannot make every expectation self-derived.
- Use synchronization in the concurrency test so calls race publication rather than merely run in sequence; do not mock filesystem operations.

#### [MODIFIED] Mix application scaffold

Remove the placeholder root behavior and empty supervisor. Keep the application passive until a real process requires supervision, and include OTP `:crypto` for hashing.

## Sequence
1. Replace the generated test with Scenario 1 and implement the smallest `Flex.Store.put/4` path that passes it.
2. Add each remaining behavior scenario in order, completing one red-green cycle and commit per scenario.
3. Remove the unused generated modules and configure `:crypto`.
4. Add the Artifact-storage capability document.
5. Run `mix format --check-formatted`, `mix compile --warnings-as-errors`, and `mix test` from `flex/`.
