# Add reinstall semantics — Behavior

Same harness as `add-github-install`: `Flex.CLI` scenarios, `FLEX_HOME` in tmp, fake transport. The Background installs `acme/hi@1.2.0` successfully first.

## Feature: Idempotent re-install

### Background:
- Given `acme/hi@1.2.0` is installed (receipt, artifact, one commit)

### Rule: The receipt's pinned hash is the truth; installs never silently diverge from it

#### Scenario: Same version intact is a no-op
- When `main(["install", "acme/hi@1.2.0"])` runs again
- Then the exit is success and output notes it is already installed
- And the state repo still has exactly one install commit
- And the receipt file bytes are unchanged

#### Scenario: Missing artifact is restored and verified
- Given the artifact's store directory was deleted
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is success
- And the store directory exists and hashes to the receipt's `artifact`
- And the state repo still has exactly one install commit

#### Scenario: Corrupt artifact is replaced by a verified copy
- Given a file inside the store directory was tampered with (made writable and modified)
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is success
- And the store directory hashes to the receipt's `artifact`

#### Scenario: Re-fetch mismatch fails loudly and changes nothing
- Given the artifact's store directory was deleted
- And the fake transport now serves different asset bytes for the same tag
- When `main(["install", "acme/hi@1.2.0"])` runs
- Then the exit is failure and stderr names the pinned hash and the actual hash
- And no store directory for `acme/hi` exists
- And the receipt file bytes are unchanged and no commit was added

## Feature: Version replacement

#### Scenario: Explicit new version replaces the receipt as a new Generation
- Given the fake transport also serves tag `v2.0.0` with a darwin/arm64 asset
- When `main(["install", "acme/hi@2.0.0"])` runs
- Then the exit is success
- And the receipt records `version: "2.0.0"` and the new `artifact`
- And the state repo has two install commits, the head being `install acme/hi 2.0.0`
- And the 1.2.0 artifact's store directory still exists

#### Scenario: latest moving on behaves as a version change
- Given `releases/latest` now returns tag `v2.0.0`
- When `main(["install", "acme/hi"])` runs
- Then the receipt records `version: "2.0.0"` and a new commit exists

## Feature: Store hashing seam

#### Scenario: hash of a stored artifact equals the hash put returned
- Given a directory published with `Flex.Store.put/4` returning hash `h`
- When `Flex.Store.hash/1` runs on the published directory
- Then the result is `h`
