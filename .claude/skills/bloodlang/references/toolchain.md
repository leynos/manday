# Toolchain, packages and capabilities (v0.0.22)

Offline equivalents: `blood --help`, `blood VERB -h`, `blood guide packages`.

## Install

| Host | Requirements |
|---|---|
| macOS 15+ on Apple Silicon | Xcode Command Line Tools |
| Linux x86-64 | glibc 2.27+, Clang 16+, an x86-64-v3 CPU (Haswell, Zen or newer) |
| Linux arm64 | glibc 2.27+, Clang 16+, Armv8.2 with dot product |
| Windows 10/11 x86-64 | Experimental; PowerShell 7 and the MSVC toolchain |

```sh
curl -fsSLO https://github.com/anomalyco/blood/raw/HEAD/tools/install/install.sh
sh install.sh                       # read it first; installs into ~/.blood
export PATH="$HOME/.blood/bin:$PATH"
blood --version
```

- Manual route: download `blood-0.0.22-<host>.tar.gz` and `SHA256SUMS.txt`
  from the release, verify the checksum, extract, and keep `blood` beside its
  `std-store` directory.
- `BLOOD_CPU=generic` targets older CPUs. WebAssembly builds need `wasm-ld`.
- `blood update` installs the latest release; `blood update --check` only
  looks. Blood sends no telemetry and never checks for updates unprompted.

## Pin the compiler

Blood breaks source compatibility between patch releases. Pin every project.

```sh
blood toolchain use 0.0.22      # writes toolchain: "0.0.22" to the manifest
blood toolchain install 0.0.22
blood toolchain list
```

- The pin lives in `workspace.blood`, or in `package.blood` when no workspace
  exists. `blood` switches to the pinned version, downloading it if missing.
- `BLOOD_TOOLCHAIN=X.Y.Z` overrides the pin. `BLOOD_OFFLINE=1` turns a missing
  version into an error.
- First-party packages lock to the compiler's release tag: run
  `blood pkg update` after changing the pin.

## Commands

| Task | Command |
|---|---|
| Scaffold | `blood new [PATH] [--name PKG] [--lib \| --workspace]` |
| Learn | `blood guide [topic\|list]`, `blood guide std` |
| Inspect a symbol | `blood show [--sig \| --docs \| --callers \| --expanded] SYM...` |
| Survey signatures | `blood map [PATH\|GLOB...] [--sig] [--docs] [--kind fn\|type\|trait\|impl\|test]` |
| Type and ownership check | `blood check [PATH\|SYM...]` |
| Lint | `blood lint [--fix [--dry-run]] [--dead]` |
| Test | `blood test [TARGET...] [-k TEXT]` (see [testing.md](testing.md)) |
| Build | `blood build [ENTRY] [-o OUT] [--dev] [--emit exe\|dylib\|cdylib\|staticlib\|ir] [--target TRIPLE]` |
| Run | `blood run [--release] [ENTRY \| FILE.blood] [-- ARGS...]` |
| Measure | `blood bench`, `blood profile ENTRY [--lines \| --alloc \| --heap-live]` |
| Dependencies | `blood pkg add\|remove\|update\|lock\|fetch\|why\|info` |
| Editor | `blood lsp` |

- Global flags: `--json`, `--format=tty|compact|json`, `--frozen`,
  `--all-errors`, `--db DIR`.
- `blood --json check` prints `{ ok, diagnostics }`. Outside a project,
  `check`, `test` and `build` exit 2 with `no_project`.
- `blood build` optimizes by default; `blood run` and `blood test` default to
  `--dev`. Overflow checks stay on in every mode.
- The store lives in `.blood/`. `--frozen` skips syncing disk edits and needs
  a prior successful `blood check`.
- Piped output is compact, which suits agents. Add `--all-errors` when you
  want every diagnostic in one pass.

## `package.blood`

```blood
Package {
    name: "app"
    entry: "app.main"
    toolchain: "0.0.22"
    deps: [
        Dep { name: "regex", source: .Blood }
        Dep { name: "http", source: .Blood, caps: [.Clock, .Fs, .Net] }
        Dep { name: "shared", source: .Path { path: "../shared" } }
    ]
    test_deps: [Dep { name: "verify", source: .Blood }]
}
```

- Only `name` is required. `entry` names what `blood run` starts.
- Sources: `.Blood` (a first-party package at your compiler's tag), `.Path`,
  `.Git { url, tag | branch | rev, path? }`. `package.lock` pins contents.
- No central registry exists. Publish by pushing a tagged Git repository;
  consumers run `blood pkg add github:owner/repo@v0.1.0`.
- The package name, the namespace and the folder should agree:
  `Package { name: "ui.desktop" }` in `pkg/ui/desktop` with
  `namespace ui.desktop`.

## `workspace.blood`

```blood
Workspace { members: ["app", "pkg/*"], toolchain: "0.0.22" }
```

`pkg/*` matches one level; `pkg/**` matches all. Commands cover every member
unless you name a target.

## Capabilities

External packages receive no ambient authority.

- Capabilities: `.Fs .Net .Process .Env .Stdio .Tty .Clock .Random .Db
  .Scheduler`.
- A direct dependency gets exactly its `Dep { caps: [..] }`. `caps: []`
  grants nothing.
- A transitive dependency needs a `Grant { via: ["http", "tls"], caps: [.Fs] }`
  in the root manifest; `via` starts at the package you added.
- `blood pkg add http` prints the `Dep` and `Grant` lines it needs. Read them
  before accepting: they are the dependency's whole authority.
- Your own package's ceiling comes from `caps` (and `test_caps`), or from its
  `needs` rows when you omit `caps`.
- FFI needs `ffi: Ffi { symbols: [..] }` locally and `allow_ffi: true` on any
  dependency that uses it. See `blood guide ffi`.

## First-party packages

Run `blood guide packages` for the list with one-line descriptions. Areas
covered: SQL and SQLite (`sql`, `bsqlite`, `pg`, `kv`), formats (`csv`,
`toml`, `yaml`, `xml`, `md`, `proto`, `cbor`, `msgpack`), compression,
networking (`http`, `grpc`, `quic`, `tls`, `jsonrpc`), text (`regex`, `diff`,
`fuzzy`, `tree_sitter`), UI (`ui`, `tui`, `terminal`), verification
(`verify`), observability (`log`, `metrics`, `otel`).

JSON and command-line parsing live in `std` and `cli`:

```blood
@derive(std.Json, Eq, Show)
struct User { id: i64, name: str }
// std.json.encode(user) -> str; std.json.decode<User>(text)? fails std.json.Bad

@derive(cli.Command)
pub struct Greet {
    @cli.Command(short: "n", help: "How many times to greet", default: "1")
    count: u64,
    @cli.Command(positional: true, help: "Who to greet")
    names: Vec<str>,
}
// cli.parse<Greet>(std.os.args())?; cli.report(usage_error) -> u8
```

## Targets

Native executables, `dylib`, `cdylib`, `staticlib`, and WebAssembly. Intel
macOS is a cross-compilation target only. `blood build --target TRIPLE`;
upstream lists the triples in `docs/targets.md`.
