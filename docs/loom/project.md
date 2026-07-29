# Project: flex

> Loom on-demand config. Keep tight; update as the project takes shape.

## Status

Greenfield — mix project scaffolded at `flex/` (plain Elixir app, no deps yet).
Product definition complete: see `docs/PRD.md` for what flex is planned to
be, `CONTEXT.md` for the vocabulary, and `docs/adr/0001–0006` for the pinned
hard decisions.

## Stack

- **Language:** Elixir `~> 1.19` (plain CLI app — **no Phoenix**)
- **Test:** ExUnit
- **CLI/packaging libs:** TBD (decided in the distribution ADR)

## Commands

Run from the `flex/` subdirectory:

| Task    | Command        |
| ------- | -------------- |
| Test    | `mix test`     |
| Build   | `mix compile`  |
| Lint    | `mix compile --warnings-as-errors` |
| Format  | `mix format`   |
| Deps    | `mix deps.get` |

## Conventions

- Follow the `elixir-phoenix-guide` skills that apply to a plain Elixir CLI app:
  `elixir-essentials`, `otp-essentials`, `testing-essentials`. (Phoenix/Ecto/
  LiveView guides don't apply — no web layer, no database.)
- Tests are the behavior contract (Loom). Materialize `behavior.md` Gherkin
  into idiomatic ExUnit tests — never `.feature` files.
- Run `mix format --check-formatted` and `mix compile --warnings-as-errors`
  before submitting a change.

## Constraints

- None recorded yet.

## Forge

- **Repository:** https://github.com/vicrdguez/flex
- **Board protocol:** `docs/github.md`
