# Add flex exec — Behavior

Scenarios run at the `Flex.CLI` run seam (below `System.halt`) with `FLEX_HOME` in tmp. Fixtures are built by hand: a store directory containing small executable shell scripts and a matching receipt file — no network, no fake transport needed.

## Feature: Run an installed binary

### Background:
- Given a receipt for `acme/hi` whose `bins` maps `"hi"` to an executable script in its store directory

#### Scenario: Exec runs the bin with args and propagates the exit status
- Given the `hi` script prints its arguments and exits with status 7
- When `run(["exec", "hi", "--flag", "value"])` executes
- Then flex's exit status is 7
- And stdout contains `--flag value`

#### Scenario: Argument separator is accepted and skipped
- When `run(["exec", "hi", "--", "--match", "x"])` executes
- Then the child receives `--match x` as its arguments

#### Scenario: Sibling executables resolve via PATH
- Given the artifact also contains an executable `helper` next to `hi`, and `hi` invokes `helper` by bare name
- When `run(["exec", "hi"])` executes
- Then the exit status is 0 and stdout contains helper's output

#### Scenario: The child keeps the working directory and environment
- Given the `hi` script prints `$PWD` and `$MARKER`, and `MARKER=42` is set in the parent environment
- When `run(["exec", "hi"])` executes from a known directory
- Then stdout contains that directory and `42`

### Rule: Lookup failures are loud and actionable

#### Scenario: Unknown bin is rejected with guidance
- When `run(["exec", "nope"])` executes
- Then the exit is failure
- And stderr names `nope`, lists `hi` as installed, and mentions `flex install`

#### Scenario: Ambiguous bin lists the providing coordinates
- Given a second receipt for `other/hi` also mapping `"hi"`
- When `run(["exec", "hi"])` executes
- Then the exit is failure and stderr lists `acme/hi` and `other/hi`

#### Scenario: Missing bin argument is a usage error
- When `run(["exec"])` executes
- Then the exit is failure and stderr shows usage
