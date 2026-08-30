# Add flex exec — Plan

## Approach
A lookup function over `Flex.State` receipts plus a thin spawn wrapper, dispatched from `Flex.CLI`. Nothing new in the store or state layers. Base decisions in `.changes/add-github-install/plan.md` remain binding.

## Implementation decisions
- **Lookup**: read every receipt (`Flex.State` gains `list_receipts/1` returning `[{source, map}]` if the base slice didn't already need it); collect `{source, bin_path}` where a `bins` key equals the requested name exactly (case-sensitive). Absolute executable path = store root + store dir (derived from receipt fields via the Store's naming, not stored) + relative bin path.
- **Missing artifact directory at exec time**: error telling the user to re-run `flex install <source>` (repair is `add-reinstall-semantics`' job, not exec's).
- **Spawn**: `Port.open({:spawn_executable, abs_path}, [:binary, :stream, :use_stdio, :exit_status, args: args, env: env, cd: cwd])`. Relay port data to `IO.binwrite(:stdio, ...)` as it arrives; on `{:exit_status, s}` return `s`. Child stderr is not captured by the port and inherits the emulator's stderr — that is the pass-through. stdin is not forwarded in this slice.
- **PATH**: child env = parent env with `PATH` replaced by `dirname(abs_path) <> ":" <> System.get_env("PATH")`.
- **Exit plumbing**: `Flex.CLI.main/1` stays `run/1` + `System.halt/1`; `run/1` returns the exit status integer so scenarios assert on it without halting the VM.
- **`--` handling**: the first `--` after the bin name is dropped; everything else after the bin name is passed verbatim. flex's own OptionParser must not eat child flags — parse only up to the bin name.
- Test executables are `#!/bin/sh` scripts written by the tests with the execute bit set; receipts are written with the same writer the base slice uses (`Flex.State.write_receipt/2`), keeping fixtures honest.

### Module shapes & seams

#### [NEW] Flex.Exec
```elixir
@spec run(flex_root, bin :: String.t(), args :: [String.t()]) ::
        {:ok, exit_status :: non_neg_integer()} | {:error, term()}
```
Lookup is a pure function over receipt data (own unit-testable core); spawn is the thin imperative shell around it.

#### [MODIFIED] Flex.CLI
`exec` subcommand dispatch; usage text.

#### [MODIFIED] Flex.State
`list_receipts/1` if not already present.

## Sequence
1. Lookup over hand-written fixtures (B5–B7 first — pure, no spawning)
2. Spawn wrapper + streaming/exit propagation (B1–B4)
3. Create docs/capabilities/run-a-tool.md (includes the stdin/TTY limitation and the ADR 0002 tight-loop note)
