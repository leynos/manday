---
name: bloodlang
description: Write, read, test and debug Blood (bloodlang, anomalyco/blood) code at v0.0.22. Use when a task touches `.blood` files, `package.blood` or `workspace.blood`, the `blood` CLI, `needs`/`fails`/`provide` effects, Blood ownership diagnostics (`live_view`, `use_after_move`, `sealed_field_read`), or a port of Rust/Go/Zig code to Blood.
---

# Blood (bloodlang) v0.0.22

Blood is Anomaly's pre-alpha systems language: native code and WebAssembly, no
garbage collector, no lifetime syntax, no `unsafe` blocks, typed effects, and
verification tooling in the box. This skill pins **v0.0.22** (commit `0d07ddc`,
released 2026-12-24).

**Trust order.** Blood breaks compatibility between patch releases, and your
training data almost certainly predates it. Resolve every doubt in this order:

1. The installed compiler: `blood guide <topic>`, `blood show --docs SYM`,
   `blood map --sig 'std.text.*'`. These work offline and always match the
   binary.
2. This skill and its references.
3. Your instincts from Rust, Zig, Swift or Go. Treat them as wrong until the
   compiler agrees.

Run `blood --version` first. If it does not print `0.0.22`, read
[release-0.0.22.md](references/release-0.0.22.md) and prefer `blood guide`
over this file wherever they disagree.

> Do not ship Blood's cryptography or TLS (`std.crypto`, `pkg/tls`, `pkg/jwt`,
> `pkg/quic` and friends) to production: upstream declares them unaudited, and
> declares known gaps in the ownership checker.

## Work loop

```sh
blood new app && cd app      # --lib for a library, --workspace for a workspace
blood test                   # inner loop: checks the tests it selects and what they reach
blood test -k TEXT           # filter by test name
blood check && blood lint    # finish gate, once, at the end
blood build app.main -o ./app   # optimized by default; --dev for -O0
blood run -- ARGS            # runs the manifest's `entry`
```

- `blood test` skips code no selected test reaches, `main()` included. Only
  `blood check` covers everything, so never skip the finish gate.
- `blood test` exits `2` when no test matches. Treat that as a failure of your
  filter, not a pass.
- The compiler keeps its incremental state in `.blood/` beside the manifest.
  Keep `.blood/` out of version control.
- Needs Clang 16+ on `PATH` (or `$BLOOD_CC`), and an x86-64-v3 or arm64 host.

## A complete program

```blood
namespace hello

pub fn greet(name: str) -> str {
    "hello, $name"
}

pub fn main() needs { std.sys.Stdio } fails { std.sys.IoError } {
    std.sys.Stdio.write_out("${greet("world")}\n")?
}

test "greets" {
    assert greet("blood") == "hello, blood"
}
```

`package.blood` beside it: `Package { name: "hello", entry: "hello.main" }`.

## The ten rules that prevent most refusals

Each rule names the diagnostic the v0.0.22 compiler emits when you break it.

1. **No imports, dots only.** Write full paths (`std.num.parse_u64`) or a bare
   `@prelude` name (`Vec`, `Option`, `Result`, `Map`, `Set`, `Box`,
   `Ordering`, `NotFound`). `::` is a `syntax_error`.
2. **`let` is already mutable.** `let mut` is `old_syntax`. `mut` belongs to
   parameters and call sites only.
3. **Say the access mode at the call.** A parameter borrows read-only unless
   declared `mut x: T` or `move x: T`, and the caller repeats the word:
   `bump(mut n)`, `sink(move v)`. Omitting it is `convention_mismatch`. A
   dot-call receiver supplies its own `mut` (`v.push(x)`).
4. **Signature order is fixed:** `fn f(x: T) -> U needs { S } fails { E }`.
5. **Variants take a leading dot:** `.Some(x)`, `.None`, `.Ok(v)`, `.Err(e)`.
   Bare `Some(x)` in an expression is `unbound_name`.
6. **No `as`, no `+` on `str`, no `/* */`.** Convert with `x.to_u64()`;
   interpolate with `"$a${b.c}"` or append with `s.push(t)`; comment with `//`
   and `///`.
7. **`.len()` is a method** on `str`, `Vec`, `Map` and slices (`unknown_field`
   otherwise).
8. **Every failure is typed and accounted for.** Propagate with `?` and list
   the type in `fails`, default with `??`, or handle with
   `try { .. } catch { .. }`. Anything else is `unhandled_failure`.
9. **Every outside-world call needs a service.** Reading a clock without
   `needs { std.sys.Clock }` is `service_wiring`. Only `main` and tests wire
   implementations, with `provide { Layer } { .. }`.
10. **Give literals a type when nothing else does.** `let count = 3` used only
    in `"${count}"` is `untyped_literal`; write `let count: u64 = 3`. Tuples
    need the same help: `let t: (u64, str) = (1, "x")`.

## Rosetta table

| You want | Write | Not |
|---|---|---|
| Mutable local | `let i: u64 = 0`; `i += 1` | `let mut i` |
| Cast | `x.to_u64()`, `x.to_i64()`, `x.to_u8()` | `x as u64` |
| Constant | `std.u64.MAX` | `u64::MAX` |
| Empty collection | `let v: Vec<u64> = []`, `Map.new()` | `Vec::new()`, `vec![]` |
| Option test | `if x is .Some(v) { .. }` | `if let Some(v) = x` |
| Early exit | `let .Some(v) = x else { return }` | `let Some(v) = x else` |
| Default | `x ?? fallback` | `x.unwrap_or(fallback)` |
| Closure | `xs.filter { x => x.ok }` | `xs.filter(\|x\| x.ok)` |
| Closure type | `A -> B`, `(A, B) -> R` | `Fn(A) -> B` |
| Comprehension | `[e.name.clone() for e in es if e.ok]` | `.iter().filter().map().collect()` |
| Stateful loop | `loop (i: u64 = 0) { .. continue(i + 1) }` | tail recursion |
| Raise | `fail .NotFound`, `fail TooBig { n }` | `return Err(..)` |
| Copy type | `@derive(Copy) struct P { .. }` | `#[derive(Clone, Copy)]` |
| Duplicate | `.clone()` (built in; never derive `Clone`) | `impl Clone` |
| Borrowed return | `fn f(a: str) -> view str` | `fn f<'a>(a: &'a str) -> &'a str` |
| Debug print | `dbg(expr)` | ad-hoc prints |
| Exit status | `pub fn main() -> u8` | `std.os.exit(1)` |
| First CLI argument | `std.os.args()[0]` (no program name) | `args()[1]` |

## What makes Blood different

Reach for these on purpose; they are the reason to use the language.

- **Effects as test seams.** A function's `needs` row lists its services;
  `provide { std.sys.MemFs }`, `std.sys.Clock.Fixed` or your own layer swaps
  the implementation in a test. The compiler resolves service calls statically,
  so this costs nothing at run time and you write no mocks.
  See [effects.md](references/effects.md).
- **Ownership without lifetimes.** The checker infers where each `view` came
  from. One writer or many readers; nothing reference-counts behind your back.
  See [ownership.md](references/ownership.md).
- **Refinement types.** `type Month = u8 where self >= 1 && self <= 12` makes
  `match m` exhaustive over twelve arms with no fallback, rejects `13` at
  compile time, and gives `Month.check(n) -> Option<Month>` at run time.
- **Contracts.** `requires cond` and `ensures { r => cond }` on free functions
  trap at run time and feed the bounds prover.
- **Verification in the test runner.** Seeded property tests with shrinking
  and `--replay` tokens, plus `pkg/verify` model checking, liveness and
  linearizability. See [testing.md](references/testing.md).
- **Structured concurrency.** `scope`, `fork`, `all`, `race`, `race_ok`,
  `with_timeout`; a scope joins every task before it returns, and tests run it
  deterministically on fibres with virtual time.
- **Checked arithmetic in release builds.** `+ - *` trap on overflow in every
  mode. Opt out per function with `@overflow(wrap)` or use `wrapping_add`.
- **Capability-scoped dependencies.** External packages get no file, network
  or process access until the manifest grants it.
  See [toolchain.md](references/toolchain.md).
- **`@derive` runs Blood at compile time:** `std.Json`, `cli.Command`,
  `http.Api`, `sql.Row`, `bind.Pack`, `abi.C`.

## Best practice in one screen

- Borrow first, `move` into a single sink second, `.clone()` last. `Vec.get`
  and `Map.get` clone on a hit; `get_view` borrows.
- Take the narrowest service a function uses (`std.sys.Fs`), never the
  `std.sys.Host` bundle. `Host` belongs in `main`.
- Model impossible states away with enums instead of paired `bool` fields.
- Mark exports `pub` and everything else `priv`. Bare items are public today,
  and upstream plans to flip that.
- Name a catch arm for each failure you expect and end with `_ => ?`. The
  linter warns on catch-alls that swallow (`SilentCatch`).
- Put tests in a sibling `foo_tests.blood`. Tests may use `?` and `provide`
  freely and need no `fails` row.
- Search the first-party packages before writing a parser, codec or client:
  `blood guide packages` lists roughly a hundred.
- Follow the lexicon: `as_*` borrows, `to_*` copies, `into_*` consumes,
  `from_*` constructs; `get` fails `NotFound`, `get_view` returns `Option`.

## References

Read only what the task needs.

| File | Read it when |
|---|---|
| [syntax.md](references/syntax.md) | Writing or reading any non-trivial Blood: types, patterns, loops, closures, strings, numbers |
| [ownership.md](references/ownership.md) | An `[access]` refusal, a `view`, a `linear` type, or a clone you want gone |
| [effects.md](references/effects.md) | Declaring services and layers, wiring `provide`, handling failures, `defer` |
| [testing.md](references/testing.md) | Tests, test layers, property tests, model checking, `blood test` flags |
| [toolchain.md](references/toolchain.md) | Installing, the CLI, manifests, dependencies, capabilities, pinning |
| [gotchas.md](references/gotchas.md) | A refusal or trap you do not recognize; before reviewing Blood code |
| [release-0.0.22.md](references/release-0.0.22.md) | Upgrading from 0.0.21, or checking what this skill verified |
| [examples/tour](examples/tour/tour_tests.blood) | You want a file that passes `blood test` on 0.0.22 to copy from |
