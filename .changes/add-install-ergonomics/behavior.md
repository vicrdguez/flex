# Add install ergonomics — Behavior

Same harness as `add-github-install`: `Flex.CLI` scenarios with `FLEX_HOME` in tmp and the fake transport; selection scenarios at the `Flex.Backend.GitHub` seam. The fake transport records every request's URL and headers for the token scenarios.

## Feature: Asset selection escape hatch

#### Scenario: Unique --match selects an unclassifiable asset directly
- Given a release whose only assets are `hi-mystery-build.tgz` and `hi-other.tgz`
- When `main(["install", "acme/hi@1.2.0", "--match", "mystery"])` runs
- Then the exit is success
- And the receipt records `asset: "hi-mystery-build.tgz"`

#### Scenario: --match narrows and the heuristic finishes
- Given a release with assets `hi-darwin-arm64-gnu.tar.gz`, `hi-darwin-arm64-musl.tar.gz`, `hi-linux-arm64-musl.tar.gz`
- When `main(["install", "acme/hi@1.2.0", "--match", "musl"])` runs
- Then the receipt records `asset: "hi-darwin-arm64-musl.tar.gz"`

#### Scenario: --match with no hit fails listing candidates
- When `main(["install", "acme/hi@1.2.0", "--match", "nothere"])` runs
- Then the exit is failure and stderr lists the release's candidate asset names

#### Scenario: --match with several coordinates is a usage error
- When `main(["install", "a/b", "c/d", "--match", "x"])` runs
- Then the exit is failure and stderr shows usage

## Feature: GitHub token support

#### Scenario: GITHUB_TOKEN is sent as Authorization
- Given `GITHUB_TOKEN` is set to `t1`
- When an install resolves against the API
- Then every recorded API request carries `authorization: Bearer t1`

#### Scenario: GH_TOKEN is the fallback and GITHUB_TOKEN wins
- Given `GITHUB_TOKEN` is unset and `GH_TOKEN` is `t2`
- When an install resolves against the API
- Then recorded API requests carry `Bearer t2`
- But when both are set, requests carry the `GITHUB_TOKEN` value

#### Scenario: Rate-limit failure names the remedy
- Given the fake transport answers the API with status 403
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is failure and stderr mentions `GITHUB_TOKEN`

## Feature: Bare-binary assets

#### Scenario: Non-archive asset installs as a wrapped single file
- Given the selected asset is `hi-darwin-arm64` (no archive extension) with executable file contents
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is success
- And the artifact root contains exactly one file named `hi` with the execute bit set
- And the receipt's `bins` is `%{"hi" => "hi"}`

## Feature: Multi-coordinate installs

#### Scenario: Two coordinates install in order with one commit each
- Given releases exist for `acme/hi` and `acme/lo`
- When `main(["install", "acme/hi@1.2.0", "acme/lo@2.0.0"])` runs
- Then both receipts exist
- And the state repo has two install commits, `install acme/hi 1.2.0` before `install acme/lo 2.0.0`

#### Scenario: A middle failure spares its neighbors
- Given `acme/bad` has no matching release and `acme/hi`, `acme/lo` do
- When `main(["install", "acme/hi@1.2.0", "acme/bad@1.0.0", "acme/lo@2.0.0"])` runs
- Then the exit is failure
- And receipts and commits exist for `acme/hi` and `acme/lo`
- And stderr summarizes the outcome per coordinate
