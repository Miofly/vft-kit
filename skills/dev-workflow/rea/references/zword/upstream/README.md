<p align="center">
  <img src="docs/assets/zword-banner.png" alt="Zword" width="560">
</p>

<p align="center">
  <strong>The reverse engineering engine built for AI agents.</strong><br>
  Decompile whole binaries in seconds. Every answer is backed by the original bytes.
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: Apache 2.0" src="https://img.shields.io/badge/license-Apache%202.0-blue"></a>
  <img alt="Written in Rust" src="https://img.shields.io/badge/written%20in-Rust-orange">
  <img alt="MCP server" src="https://img.shields.io/badge/MCP-native-black">
  <img alt="Platforms" src="https://img.shields.io/badge/platforms-Linux%20%7C%20macOS%20%7C%20Windows-lightgrey">
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#use-it-from-your-agent">Agents</a> ·
  <a href="#use-it-from-the-terminal">Terminal</a> ·
  <a href="#what-it-reads">Formats</a> ·
  <a href="#benchmarks">Benchmarks</a> ·
  <a href="#documentation">Docs</a>
</p>

---

Zword reads executables, libraries, firmware and app packages. It finds their functions, follows every reference and decompiles machine code to clean, typed C. Point your agent at a binary and ask what it does. You get the function, its callers, its pseudocode and the evidence behind each answer, all in one call.

It ships as two binaries with no runtime to install: `zword` for the terminal and scripts, and `zword-mcp`, an MCP server that many agents can share at once.

## Why Zword

**⚡ Whole-binary speed.** Zword decompiles every function in a 12,000-function binary in under 7 seconds. Across five real-world binaries it turned 34,063 functions into pseudocode in 18 seconds, and not one failed.

**🧠 Built for agents from day one.** MCP is native here, not bolted on. Agents get one-call tools for find, decompile, callers, strings and diffs. Answers are compact and come back in pages, so even huge functions fit a model's context. Many agents can share one server, and an interrupted sweep picks up where it stopped.

**🔍 Answers you can trust.** Every answer says what was read directly from the file and what was inferred. Each function carries an explicit `complete` or `partial` status, and pseudocode cites the original instructions. On every gate run, more than 300 decompiled functions are recompiled and executed against the original binaries.

**📖 Pseudocode people actually read.** Measured function by function against Ghidra 12.2, Zword's output wins **53 to 33**, with 18 ties. It has 35% fewer `goto`s, 78% fewer unknown values and no `DAT_` placeholder names. It names imports, strings and globals, prints recovered struct definitions, and infers `void` returns.

**📦 Goes where the code lives.** Zword works inside IPSWs, kernelcaches, dyld shared caches, APKs, IPAs, disk images and console packages. It keeps each piece's original coordinates, so every answer points back to the exact bytes.

**🦀 One Rust binary.** No JVM, no Python and no project setup. Run it on Linux, macOS or Windows, on a laptop, in CI or in a container.

## Benchmarks

<p align="center">
  <img src="docs/assets/zword-vs-ghidra.png" alt="Zword vs Borer 0.3 vs Ghidra 12.2, decompiling every function in eight binaries: Zword is 39 times faster than Ghidra and 5.4 times faster than Borer, with 41 times less memory than Ghidra and 4.9 times less than Borer" width="900">
</p>

The task was to analyse each binary and decompile every function in it. Across eight real binaries, Zword finished all of them in **61 seconds**. Ghidra 12.2, in its fastest headless configuration, took **39 minutes**. Zword never needed more than 57 MB of memory; Ghidra peaked at 2.9 GB. Both ran on the same machine, sandboxed and pinned to one CPU core. The full table is in [benchmarks/results/ghidra-compare-3](benchmarks/results/ghidra-compare-3/summary.md); those runs used the November 2026 build `3a7c67b8`, and measurements of the 0.2 releases are in progress.

The other open-source decompilers are slower still. Decompiling every function took radare2 and rizin between 34 seconds and 15 minutes of CPU time per binary; Zword took 0.4 to 20 seconds on the same binaries ([full comparison](benchmarks/results/mainstream-compare-3/summary.md)).

### Zword vs Borer vs Ghidra

<p align="center">
  <img src="docs/assets/zword-borer-ghidra.png" alt="Zword vs Borer 0.3 vs Ghidra 12.2 on eight binaries: wall time 61 s, 5 min and 39 min; peak memory 56 MB, 383 MB and 2.9 GB; first answer 90 ms, 363 ms and 6.3 s; 1,203, 918 and 974 decompiled functions that run correctly out of 1,600; 47, 47 and 37 agent questions answered correctly out of 47" width="900">
</p>

Same eight binaries, same machine, same sandbox, one core each. Zword decompiles every function **5.4 times faster than Borer and 39 times faster than Ghidra**, with **a fifth of Borer's memory and a fortieth of Ghidra's**. It also produces more correct code: when decompiled functions are recompiled and run against the original machine code, 1,203 of 1,600 of Zword's agree on every input, against Ghidra's 974 and Borer's 918. On the agent questions (find a function, follow cross-references, decompile), Zword answers all 47 correctly, each in a single call.

### What this changes in a real engagement

- **Triage a whole target before your coffee cools.** shell32.dll has 34,000 functions. Zword decompiles all of them in 21 seconds; Ghidra takes 11 minutes. Your first look at a new firmware image, app or malware family starts with every function already readable.
- **Answers while you're still thinking.** Zword answers its first question on a fresh binary in about a tenth of a second, with no project to create and no auto-analysis to wait for. An agent can ask hundreds of questions in the time a GUI tool spends loading.
- **Run it anywhere, many at once.** At about 60 MB a binary, a laptop runs dozens of analyses side by side, and a standard CI runner can check every build. Ghidra needs between half a gigabyte and 3 GB for each one.
- **Diff every release, not just the big ones.** Re-decompiling a new version takes seconds, so patch diffing and regression hunting can cover every build.
- **Lower bills at scale.** 39 times less CPU time means 39 times fewer machine-hours when you sweep thousands of samples in the cloud.

**Pseudocode readability against Ghidra 12.2.** The test set is 105 functions from five real binaries: GNU tar, Python 3.12, notepad.exe, ntdll.dll and an Apple arm64 Mach-O. Each function is scored on lines, `goto`s, casts, untyped declarations, raw addresses and unknown values.

| | Zword | Ghidra 12.2 |
| --- | ---: | ---: |
| **Functions won** | **53** | 33 |
| Ties | 18 | 18 |
| `goto` statements | **92** | 142 |
| Labels | **36** | 100 |
| Unknown values | **22** | 102 |
| `DAT_` placeholder names | **0** | 248 |
| Total nesting depth | **159** | 244 |
| Median function length (lines) | **17** | 21.5 |

**Whole-binary decompilation.** Every function, one command, timed end to end:

| Binary | Functions | Time | Failed |
| --- | ---: | ---: | ---: |
| GNU tar (ELF x64) | 1,038 | 0.96 s | 0 |
| notepad.exe (PE x64) | 522 | 0.61 s | 0 |
| ntdll.dll (PE x64) | 6,351 | 4.12 s | 0 |
| Python 3.12 (ELF x64, stripped) | 12,247 | 6.71 s | 0 |
| Apple Mach-O (arm64) | 13,905 | 5.94 s | 0 |

**Checked by execution.** On every gate run, decompiled functions from tar and notepad are recompiled and run against the original binaries: 311 of them pass.

These numbers come from the release-candidate build, measured on Linux with 32 CPUs. Method, metric definitions and the reproduction command are in [benchmarks/scorecard](benchmarks/scorecard/README.md). The evidence and corpus policy for published comparisons is in [Benchmarks](benchmarks/README.md).

## Quick start

**Download a prebuilt package.** There is one archive each for Linux, Windows and macOS, on x86-64 and ARM64, with `zword`, `zword-mcp` and the guides inside. [Pick your archive and verify it](docs/install.md#prebuilt-binaries), extract it, and put the folder on your `PATH`.

```sh
zword-mcp setup          # adds Zword to Claude Code, Claude Desktop and Cursor
```

**Or build from source.** This needs Rust 1.98 or newer. On Windows, use the Visual Studio C++ Build Tools or MinGW-w64. Every platform is covered in [docs/install.md](docs/install.md).

```sh
cargo install --locked --path . --bin zword --bin zword-mcp
zword-mcp setup
```

Then ask your agent: *"What does the function that calls `CreateFileW` in app.exe do?"*

Not sure what a file is? [Start with an unfamiliar file](docs/quickstart.md#start-with-an-unfamiliar-file) shows how to inspect it before choosing an analysis tool.

## Use it from your agent

`zword-mcp setup` finds the MCP clients installed on your machine. It creates a store (`~/zword/store`) and a samples folder (`~/zword/samples`), then registers Zword with each client. It never overwrites an existing entry without `--force`, it backs up any file it changes, and it never touches the network. `--print` previews the changes without writing anything.

To register Zword with Claude Code by hand:

```sh
claude mcp add zword -- /abs/path/zword-mcp --store /abs/path/zword-store --import-root /abs/path/samples
```

**What your agent can ask**

| Question | Tool call |
| --- | --- |
| Where is a function, and is it exported? | `find_function {"path":"app.exe","name":"CreateFileW"}` |
| Which function contains this address? | `function_at {"path":"app.exe","address":"0x14000ca5c"}` |
| Decompile it | `decompile {"path":"app.exe","name":"main"}` |
| Who calls it, and what does each caller do? | `callers {"path":"app.exe","name":"CreateFileW","decompile_rows":2}` |
| What does each caller pass in? | `caller_args {"path":"app.exe","name":"CreateFileW","arg":1}` |
| Which code uses this string? | `find_string {"path":"app.exe","text":"usage:","decompile_rows":1}` |
| Objective-C or Swift classes | `metadata {"path":"App","kind":"classes"}` |
| C++ classes, vtables and virtual calls | `list_classes {"path":"app.exe"}`, then `read_class {"path":"app.exe","class":"CShellView"}` |
| A function inside an IPSW, kernelcache or dyld cache | `decompile {"path":"iPhone.ipsw","image":"kernelcache.release.v53!com.apple.kernel","name":"_read"}` |
| What changed between two versions? | `diff_binaries {"old_path":"app-1.0.exe","new_path":"app-1.1.exe","view":"changed"}` |
| Search bytes, instructions or constants | `search_bytes`, `search_instructions {"pattern":"call ->CreateFileW"}`, `search_constants {"name":"crc32"}` |
| Run a decoder on these bytes | `emulate_function {"path":"app.exe","name":"decode","args":["hex:1f2e3d","3","buf:64"]}` |
| Use my PDB, DWARF or struct definitions (embedded DWARF and a matching PDB load on first decompile; `debug_info: false` opts out) | `load_debug_info`, `define_types`, `apply_type` |
| Name library functions in a stripped static binary | `apply_signatures {"path":"server"}`, then `signature_matches` |
| Rename things and keep the names | `annotate {"path":"app.exe","edits":[{"kind":"function_name","address":"0x140001000","value":"parse_header"}]}` |
| Break on a function in the running program | `debug_open`, `debug_breakpoint {"function":"parse"}`, `debug_run` |

Answers are brief by default: the answer, its `status`, and what was `inferred`. Every name says where it came from: an export, a symbol table, a Go runtime table, a library signature or your own annotation. Add `"detail":"full"` for complete provenance, including evidence, artifact IDs, extents and every call site. Large answers stay within the size an MCP client accepts, and each one includes `next_call`, the exact call that fetches the next page.

**Share one server between many agents.** Run it over HTTP on loopback:

```sh
zword-mcp --listen 127.0.0.1:8765 --store /abs/path/zword-store --import-root /abs/path/samples
claude mcp add --transport http zword http://127.0.0.1:8765/mcp
```

The setup command exposes a compact core catalog and lets agents discover specialist tools on demand. Use `--tools all`, or combine groups such as `--tools core,apple`.

[Agent quickstart](docs/quickstart-agents.md) · [Agent workflow guide](docs/agent-workflow.md)

## Use it from the terminal

Zword keeps its analysis in `./.zword` (or `--store DIR`) and reuses it in later commands.

```sh
zword find-function ./app parse_header        # where is it?
zword callers ./app parse_header              # who calls it?
zword decompile ./app parse_header --text     # what does it do?
zword find-string ./app 'usage:'              # who uses this string?
zword sweep-export ./app --output app.tsv     # decompile everything
```

**Bring your Ghidra and IDA work with you.** `zword interop-import` reads names, comments and prototypes from a Ghidra XML export, an IDA `.idc` or `.map` file, `nm` output or CSV. `zword interop-export` writes them back out as an IDAPython or Ghidra script. [Coming from Ghidra or IDA](docs/coming-from-ghidra.md)

**Name stripped library code.** `zword libsig-build --system` builds signature sets from the static libraries on your machine, and `zword libsig-apply` names the matching functions. [Library signatures](docs/library-signatures.md)

`zword --help` lists every command, and the [command reference](docs/cli-reference.md) explains each one.

## What it reads

| Area | Supported |
| --- | --- |
| **Executables and libraries** | ELF and `.so`; PE/PE32+ `.exe`, `.dll`, `.sys`, `.efi` and friends; Mach-O thin, universal and fileset |
| **Instruction sets** | x86-64, i386, AArch64 (including arm64e), ARM32 and Thumb, RISC-V, PowerPC, MIPS32/64, R5900, Cell PPU and SPU |
| **Apple** | IPSW, kernelcaches, dyld shared caches with subcaches, chained fixups, Objective-C and Swift metadata, IMG4/IM4P, iBoot, SEP, RTKit, DeviceTree, APFS, OTA and cryptex archives |
| **Managed and bytecode** | .NET CIL, Android DEX, Java class, JAR and JMOD, WebAssembly |
| **Containers** | ZIP, IPA, APK, UDIF disk images, HFS+, APFS, static archives (`.a`, `.lib`) and objects |
| **Consoles** | PS1, PS2 and PS3 executables, original Xbox XBE, and PlayStation 1–5 disc and package formats |
| **Analysis** | Whole-binary function discovery; typed C pseudocode with recovered structs, arrays, switches and loops; cross-references; callers and callees; strings and their users; imports and exports; C++ classes and vtables; Go runtime tables; MSVC, Itanium, Rust and Swift demangling |

[Apple platform](docs/apple-platform.md) · [Kernelcache](docs/kernelcache.md) · [dyld shared cache](docs/dyld-shared-cache.md) · [Objective-C and Swift](docs/objc-swift-metadata.md)

## Documentation

[Install](docs/install.md) · [Quickstart](docs/quickstart.md) · [Agent quickstart](docs/quickstart-agents.md) · [Agent workflow](docs/agent-workflow.md) · [Command reference](docs/cli-reference.md) · [Pseudocode semantics](docs/pseudocode-semantics.md) · [Coming from Ghidra or IDA](docs/coming-from-ghidra.md) · [Apple firmware](docs/apple-firmware.md) · [Changelog](CHANGELOG.md) · [Security](SECURITY.md)

## License

Zword is licensed under the [Apache License, Version 2.0](LICENSE). Third-party components keep their own licenses and notices. Release archives include `THIRD-PARTY-NOTICES.txt`.
