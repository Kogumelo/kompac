# Kompac

- Tests: `swift build && swift test` (about 5 s; the 7zz in `vendor/` is used, no setup needed). The same command is the Kommand merge gate (`verify` in `~/.kommand/projects/kompac.toml`): a red test refuses the merge, so never leave a timing-dependent test — cancellation tests hold the operation with `CancelGate` instead of sleeping.
