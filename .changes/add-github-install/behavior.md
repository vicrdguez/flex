# Add GitHub install — Behavior

All CLI-feature scenarios run through `Flex.CLI.main/1` with `FLEX_HOME` pointing at a tmp directory and the HTTP transport replaced by a test fake serving canned release JSON and archive fixtures. No test touches the network. GitHub-backend scenarios test `Flex.Backend.GitHub` directly at its own seam with the same fake transport.

## Feature: Install a tool from GitHub releases

### Background:
- Given `FLEX_HOME` points at an empty temporary directory
- And the fake transport serves a release for `acme/hi` with tag `v1.2.0` whose darwin/arm64 asset is a tar.gz containing an executable `hi-v1.2.0-aarch64-apple-darwin/hi`

#### Scenario: Install with explicit version stores artifact, receipt, and commit
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is success
- And a store directory for the artifact exists containing `hi-v1.2.0-aarch64-apple-darwin/hi`
- And `state/receipts/github/acme/hi.exs` parses (via `Code.string_to_quoted` literal lift) to a map with `source: "acme/hi"`, `version: "1.2.0"`, `tag: "v1.2.0"`, the asset filename, `artifact` equal to the store directory's tree hash, and `bins` mapping `"hi"` to its path relative to the artifact root

#### Scenario: Install without version resolves the latest release
- Given the fake transport serves `releases/latest` returning tag `v1.2.0`
- When `main(["install", "acme/hi"])` runs
- Then the receipt records `version: "1.2.0"` and `tag: "v1.2.0"`

#### Scenario: Literal non-semver tag resolves verbatim
- Given the release's tag is `hi-1.2.0`
- When `main(["install", "acme/hi@hi-1.2.0"])` runs
- Then the receipt records `version: "hi-1.2.0"` and `tag: "hi-1.2.0"`

#### Scenario: First install initializes the state repo lazily
- Given `$FLEX_HOME/state` does not exist
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then `$FLEX_HOME/state` is a git repository with exactly one commit

#### Scenario: Each install is one commit with the pinned message
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the state repo's head commit message is `install acme/hi 1.2.0`

#### Scenario: Zip asset installs end to end
- Given the release's selected asset is a `.zip` containing an executable `hi`
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is success
- And the receipt's `bins` maps `"hi"` to `"hi"`

### Rule: Failures leave no trace — no receipt, no commit, nonzero exit

#### Scenario: Unknown version fails naming coordinate and version
- When `main(["install", "acme/hi@9.9.9"])` runs and no release has tag `9.9.9` or `v9.9.9`
- Then the exit is failure and stderr names `acme/hi` and `9.9.9`
- And no receipt file exists and the state repo has no install commit

#### Scenario: Ambiguous assets fail listing candidates
- Given the release has two darwin/arm64 tar.gz assets
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is failure and stderr lists both asset names
- And no receipt file exists

#### Scenario: No matching asset fails listing all assets
- Given the release only has linux assets
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is failure and stderr lists the release's asset names

#### Scenario: Artifact with no executables fails the install
- Given the selected asset's archive contains no executable regular file
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is failure
- And no receipt file exists and no store directory was published

#### Scenario: Already-receipted coordinate is rejected
- Given `acme/hi` was installed successfully
- When `main(["install", "acme/hi@1.2.0"])` runs again
- Then the exit is failure and stderr says it is already installed
- And the state repo still has exactly one install commit

#### Scenario: Malformed coordinate is a usage error
- When `main(["install", "not-a-coordinate"])` runs
- Then the exit is failure and stderr shows the `owner/repo[@version]` usage

## Feature: GitHub backend resolution and asset selection

### Rule: Explicit versions match the literal tag, then the v-prefixed tag

#### Scenario: v-prefix fallback issues a second tag request
- Given the fake transport 404s `releases/tags/1.2.0` and serves `releases/tags/v1.2.0`
- When `resolve("acme/hi", "1.2.0")` runs
- Then the result is `{:ok, %Flex.Pkg{}}` with `version: "1.2.0"` and `tag: "v1.2.0"`

### Rule: Selection filters candidates, then prefers archives by pinned extension order

#### Scenario Outline: Asset selection for darwin/arm64
- Given a release whose assets are named <assets>
- When the backend selects an asset for `{:darwin, :arm64}`
- Then the outcome is <outcome>

Examples:
| assets | outcome |
| hi-aarch64-apple-darwin.tar.gz, hi-x86_64-unknown-linux-musl.tar.gz | hi-aarch64-apple-darwin.tar.gz |
| hi-macos-arm64.zip, hi-linux-arm64.zip | hi-macos-arm64.zip |
| hi-osx-aarch64.tar.gz, hi-osx-aarch64.tar.gz.sha256, checksums.txt | hi-osx-aarch64.tar.gz |
| hi-darwin-arm64.tar.gz, hi-darwin-arm64.zip | hi-darwin-arm64.tar.gz |
| hi-darwin-universal.tar.gz, hi-linux-amd64.tar.gz | hi-darwin-universal.tar.gz |
| hi-darwin-arm64.tar.gz, hi-darwin-arm64-build2.tar.gz | {:error, :ambiguous, [both names]} |
| hi-linux-amd64.tar.gz, hi-windows-amd64.zip | {:error, :no_match, [all names]} |
