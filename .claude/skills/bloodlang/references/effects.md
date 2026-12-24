# Effects: services, layers and failures (v0.0.22)

Offline equivalent: `blood guide effects`.

## Signatures

```blood
fn save_note(path: str, body: [u8]) -> u64
    needs { std.sys.Fs, std.sys.Clock } fails { std.sys.IoError } {
    let ts = std.sys.Clock.now()
    std.sys.Fs.write_atomic(path, body)?
    ts
}
```

- `needs { .. }` lists services (or bundles of services) the body uses.
- `fails { .. }` lists error types the body may raise. Error types are plain
  structs or enums that satisfy `Discard`.
- The return type comes first. Tests infer their own `fails` row.
- Call a service operation through the service's name:
  `std.sys.Clock.now()`. No handle or context parameter exists.

## Services, layers, bundles

```blood
pub service Greeter default Greeter.Plain { fn greet(name: str) -> str; }
pub layer Greeter.Plain: Greeter { fn greet(name: str) -> str { "hi $name" } }
pub layer Greeter.Loud:  Greeter { fn greet(name: str) -> str { "HI $name" } }
pub bundle Quiet = { std.sys.Clock.Fixed, Greeter.Plain }

fn welcome(name: str) -> str needs { Greeter } { Greeter.greet(name) }

test "loud" {
    provide { Greeter.Loud } { assert welcome("bo") == "HI bo" }
}
```

- A **service** declares operations. A **layer** implements one. A **bundle**
  names a group of layers.
- Name layers `Service.Impl`: `.Live` for production, `.Memory` for
  in-memory, other suffixes for behaviour (`Clock.Fixed`, `Stdio.Null`).
- `default L` lets `main` obtain `L` with no `provide`, provided `L` is
  stateless, parameterless and infallible. Tests always write `provide`.

## Wiring with `provide`

- Roots wire: `main` and `test` blocks. A helper that calls `provide` for a
  host service without holding it is `service_wiring`.
- `main` omits from `needs` whatever it provides itself.
- `provide { std.sys.Host } { .. }` supplies the standard host bundle (Fs,
  Clock, Process, Net, Dns, Poll, Signals, Env, Stdio, Tty, Random,
  TlsRoots). It excludes `std.os.Libc` and `std.tasks.*`.
- Write single-service layers bare: `provide { std.sys.Clock.Fixed }`. Use
  `Service = Layer` only to disambiguate.
- One `provide` sorts its layers by dependency and drops stateful ones in
  reverse order.
- Wrapping layers (`layer S.Log: S needs { S } { fn op(..) { .. } .. }`) stack
  left to right above the base: `provide { S.Live, S.Auth, S.Log }` puts
  `S.Log` nearest the body. A trailing `..` delegates the operations you did
  not override.
- Stateful layers may take `view` or `move` constructor state (never `mut`:
  `layer_captures_borrow`), bind `let` steps, and register `defer` /
  `errdefer` cleanup.
- A layer operation may narrow the service operation's `fails` row, never
  widen it.

Wiring diagnostics: `service_wiring`, `missing_provider`,
`ambiguous_provider`, `provider_cycle`, `effect_kind_mismatch` (a non-service
in `needs`).

## Standard services

| Service | Production | Test layers |
|---|---|---|
| `std.sys.Fs` | host | `std.sys.MemFs`, `std.sys.SimFs` (fault injection), `Fs.Empty` |
| `std.sys.Clock` | `Clock.Live` | `Clock.Fixed`, `Clock.Test` + `Clock.TestControl` |
| `std.sys.Stdio` | host | `Stdio.Capture`, `Stdio.Null`, `Stdio.BrokenPipe`, `Stdio.Full` |
| `std.sys.Env` | host | `Env.Test` + `Env.TestControl` |
| `std.sys.Random` | host | `Random.Fixed` |
| `std.sys.Net` | `Net.Live` | `std.sim.NetEnv` |
| `std.tasks.Tasks` | `std.tasks.PoolTasks` | `std.tasks.Tasks.Deterministic` + `std.tasks.SimClock` |
| `std.mem.Arena` | `provide { std.mem.Arena } { .. }` | same |

Find the rest with `blood map --sig 'std.sys.*'`.

## Raising and handling failures

```blood
@derive(Copy, Show) pub enum ParseError { Empty, TooBig { n: u64 } }

fn parse_qty(s: str) -> u64 fails { ParseError } {
    if s.is_empty() { fail .Empty }
    let n = std.num.parse_u64(s) ?? 0
    if n > 100 { fail .TooBig { n } }
    n
}

let a = parse_qty(text)?                       // propagate
let b = parse_qty(text) ?? 1                   // default
let c = try { parse_qty(text)? } catch {       // handle
    ParseError.TooBig { n } => n,
    ParseError.Empty => 0,
}
let d = try parse_qty(text)                    // Result<u64, ParseError>
```

- `fail .Variant` infers the type when exactly one `fails` type has that
  variant. Otherwise qualify it.
- `?` propagates a failure. On an `Option` or `Result` value it returns
  `.None` / `.Err(e)` early when the function returns that enum.
- `??` defaults a failure or a `.None`; it associates to the right.
- `catch` must cover every failure the body raises, or end with `_ => ?`
  (re-raise) or `_ => v`. Join patterns with `|`, across error types too.
- A final `e => ..` arm catches the remainder. With one type left, `"$e"`
  prints it. With several, you may only re-raise (`fail e`); give each type
  its own arm instead.
- An arm for a failure the body cannot raise is `unreachable_catch_arm`.
- The linter flags catch-alls that drop the error and arms returning `()` or
  `""` (`SilentCatch`, `EmptyCatchSwallow`).

## `main`

```blood
pub fn main() -> u8 needs { std.sys.Env, std.sys.Stdio } {
    try {
        run(std.os.args())?
        0
    } catch {
        e => { std.sys.Stdio.eprintln("app: $e"); 1 }
    }
}
```

- `main` returns `()` or a `u8` exit status.
- An uncaught failure prints `blood failure:` and exits 1. A trap exits 101.
  Catch failures in `main` to print something a user can act on.
- `std.os.args()` excludes the program name.

## `defer` and `errdefer`

- `defer action` runs in reverse order on fallthrough, `return`, `?`, `fail`,
  `break` and `continue`. **Traps skip defers.**
- `errdefer action` runs only on failure and cannot itself fail.
- `defer close(move fd)?` propagates a cleanup failure on normal exit; during
  unwinding the original failure wins.
- Leaving a `defer` body by `return`, `?` or `break` is `jump_out_of_defer`.

## Failures versus traps

| | Failure | Trap |
|---|---|---|
| Cause | `fail`, a failing callee | Overflow, bounds, `/ 0`, broken contract, failed `assert` outside tests |
| Typed | Yes, in `fails` | No |
| Recoverable | `?`, `??`, `catch` | No |
| Runs `defer` | Yes | No |
| Exit status | 1 | 101 |

Design recoverable conditions as failures. Reserve traps for bugs.
