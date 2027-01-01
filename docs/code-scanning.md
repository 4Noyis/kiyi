# CodeQL coverage assessment

**v1.9 proposal.** Trial two manual builds on a disposable Mac before considering a CI check. This review maps compiler inputs only. No CodeQL database or scan results were produced, and the proposal requires no changes to GitHub permissions.

## What to measure

| Database | Build to trace | Expected production inputs |
| --- | --- | --- |
| Swift app (`swift`) | [Tools/update-build.sh](../Tools/update-build.sh) with the scratch bundle layout from [factory.sh](../factory.sh) | All 15 files in `Sources/*.swift`, compiled together as module `Kiyi`. Check extraction of `Session`, `DiscordRelay` and `UpdateTrack`. |
| Native engine (`cpp`) | [Tools/build-engine.sh](../Tools/build-engine.sh) with an absolute, empty output directory | [ParentWatch.c](../Native/ParentWatch.c) compiled as C11, plus seven C99 files under [Vendor/byedpi](../Vendor/byedpi) compiled with `_DEFAULT_SOURCE`. |

The seven vendored units are `packets.c`, `main.c`, `conev.c`, `proxy.c`, `desync.c`, `mpool.c` and `extend.c`. Keep them in scope and track upstream findings separately. Check the `watch_parent` constructor and included headers such as `kavl.h`. Count headers separately from translation units. The macOS build omits `win_service.c` and inactive platform branches.

The default Swift build excludes the Sparkle code inside [Updater.swift](../Sources/Updater.swift). For release coverage, repeat in a separate database with the [verified framework](../Tools/update-dependency.sh) and a disposable fixture public key as in [test-sparkle.sh](../Tools/test-sparkle.sh). Verify that `ChannelDelegate` was extracted. Sparkle's prebuilt implementation, system frameworks, test fixtures, release tools and scripts are outside these targets.

## Feasibility

[GitHub's build options](https://docs.github.com/en/code-security/reference/code-scanning/codeql/build-options-for-compiled-languages) describe Swift autobuild for Xcode projects. Kıyı invokes `swiftc` directly. Confirm the tracer captures that invocation before relying on Swift results. Swift requires a build. For C, tracing Clang preserves the actual macOS flags and header paths that a buildless scan would have to infer.

Start with macOS 26, Xcode 26 and one architecture. Verify the selected compiler against [supported languages](https://codeql.github.com/docs/codeql-overview/supported-languages-and-frameworks/) and [system requirements](https://codeql.github.com/docs/codeql-overview/system-requirements/) for the chosen CLI. The current tables list Swift through 6.3, require Rosetta 2 for traced builds on Apple silicon and limit macOS 27 or macOS 26 with Xcode 27 to build mode `none`. The [CI runner label](../.github/workflows/ci.yml) alone cannot establish compatibility.

## Trial and decision

1. Record commit, host, architecture, SDK, compiler, CLI and query pack versions. Use fresh outputs and module caches, without release credentials. Confirm each target builds independently.
2. Use [database create](https://docs.github.com/en/code-security/reference/code-scanning/codeql/codeql-cli-manual/database-create) with an explicit language and `--command` per build. Use [database analyze](https://docs.github.com/en/code-security/reference/code-scanning/codeql/codeql-cli-manual/database-analyze) with the default security suite. Keep databases and SARIF local.
3. Compare extracted declarations and file paths with the inputs at that commit. Record omissions, extraction warnings, elapsed time and findings by owner. Treat missing inputs or branches as coverage gaps even if there are zero alerts.
4. Repeat from a clean checkout. Recommend each target independently only after reproducible extraction and review of findings. Keep [recovery tests](recovery.md) and update checks for runtime behavior and interactions across the Swift and C processes.
