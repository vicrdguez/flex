# Add local Artifact storage Behavior

## Feature: Put prepared directories into the Artifact store

### Rule: Artifact identity represents the stored filesystem tree

#### Scenario: 1. Publish a Git-compatible immutable Artifact
- Given a missing Store root
- And a prepared directory containing nested regular and executable files, hidden VCS content, hard-linked paths, and absolute, escaping, and dangling symlinks
- When the caller invokes `Flex.Store.put/4` with name `tool` and version `1.2.3`
- Then it returns `{:ok, %{tree_hash: hash, path: path}}`
- And `hash` is the full lowercase Git SHA-256 tree ID produced by an independent Git oracle
- And `path` is the absolute path `<store>/<hash>-tool-1.2.3`
- And every represented entry and symlink target exists unchanged in the Artifact
- And hard-linked source paths are independent files in the Artifact
- And the source directory remains unchanged
- And the Store root and the Artifact root are `0700`, inner Artifact directories and executable files are `0555`, and other files are `0444`

#### Scenario: 2. Empty directories participate in identity
- Given one prepared directory is empty
- And another prepared directory contains only an empty directory named `empty`
- When the caller puts both directories
- Then their tree hashes differ
- And the second tree hash is `9fc689a402e1fd0bf84615acc428a0fb714b36fe32941d3846e7460f77e5e8e5`
- And the published second Artifact contains the empty directory

#### Scenario Outline: 3. Reject invalid Store inputs
- Given <invalid input>
- When the caller invokes `Flex.Store.put/4`
- Then it returns `{:error, {:invalid_input, detail}}`
- And no Artifact is published

Examples:
| invalid input |
| a missing source path |
| a regular file as the source root |
| a symlink to a directory as the source root |
| an empty package name |
| a package name containing `/` |
| an empty resolved version |
| a resolved version containing `/` |

#### Scenario: 4. Reject unsupported filesystem entries without residue
- Given a prepared directory containing a FIFO at `run/pipe`
- When the caller invokes `Flex.Store.put/4`
- Then it returns `{:error, {:unsupported_entry, "run/pipe"}}`
- And no Artifact is published
- And that call's staging directory is removed

### Rule: Publication is idempotent and collision-safe

#### Scenario: 5. Repeat a completed put
- Given a valid Artifact already exists for a prepared directory, name, and version
- When the caller puts the same prepared directory, name, and version again
- Then both calls return the same tree hash and path
- And only one published Artifact path exists

#### Scenario: 6. Race concurrent puts
- Given no Artifact exists for a prepared directory, name, and version
- When concurrent callers put the same prepared directory, name, and version
- Then every caller returns the same successful result
- And only one published Artifact path exists
- And each losing call removes its staging directory

#### Scenario: 7. Keep readable paths distinct from content identity
- Given one prepared directory
- When the caller puts it as `tool` version `1.0`
- And the caller puts it as `renamed-tool` version `2.0`
- Then both results have the same tree hash
- But they have separate published Artifact paths

### Rule: Existing Artifacts are verified before reuse

#### Scenario: 8. Repair permission drift
- Given a valid existing Artifact whose root mode has drifted to `0777` and whose inner files and directories have gained write bits
- When the caller puts the same prepared directory, name, and version again
- Then the call succeeds with the existing tree hash and path
- And the Artifact root is restored to `0700`
- And inner Artifact directories and executable files are restored to `0555`
- And other files are restored to `0444`

#### Scenario: 9. Refuse corrupted existing content
- Given an existing Artifact whose stored file bytes no longer match its path's tree hash
- When the caller puts the original prepared directory, name, and version again
- Then it returns `{:error, {:corrupt_artifact, path}}`
- And the corrupted Artifact is not replaced
- And that call's staging directory is removed
