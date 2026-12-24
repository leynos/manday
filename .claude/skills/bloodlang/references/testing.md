# Testing and verification (v0.0.22)

Offline equivalent: `blood guide testing`. API: `blood map --sig 'verify.*'`.

## Test blocks

```blood
test "greets" { assert greet("blood") == "hello, blood" }

test "reads the page size from a file" {
    provide { std.sys.MemFs } {
        std.sys.write_text("page_size.txt", "50\n")?
        assert page_size() == 50
    }
}
```

- Put tests in a sibling `foo_tests.blood`. `*_spec.blood`, `tests.blood` and
  inline `test` blocks also work. Builds skip test files.
- A test may use `?` and `provide` and needs no `fails` row. A `?` that fails
  fails the test with that error.
- `assert a == b` prints both sides on failure.
- Helpers: `std.test.assert_eq(label, got, want)`, `std.test.fail_msg(label)`.
- Prefix cross-file assertion helpers with `assert`, `expect`, `check` or
  `verify`, or the `assertless_test` lint flags their callers.
- `dbg(expr)` prints to stderr with `file:line` and returns the value. Release
  builds strip it and warn `dbg_in_release`. External dependencies cannot call
  it (`dbg_in_external`); they log through `std.Log`.
- Use `std.test.TempDir.with_prefix("t")?` with
  `defer std.test.TempDir.close_quiet(move t)` when a test needs a real
  disk. Never hard-code `/tmp/..`.

## Test layers

Swap services with `provide`; see the table in [effects.md](effects.md).
State is fresh per `provide` block. Capture output like this:

```blood
test "greets each name" {
    provide { std.sys.Stdio.Capture } {
        greet(Greet { count: 2, names: ["ana"] })?
        assert std.sys.Stdio.Capture.stdout_text()? == "hello, ana\nhello, ana\n"
    }
}
```

`std.sys.SimFs` with `std.sim.SimDisk` injects disk faults
(`std.sim.Disk.faults(.{ eio_at: 2, space: 0 })`), so you can test that a
failed write leaves the original file intact.

## Property tests

```blood
fn page_count(rows: u64) -> u64 { rows / 25 }

test "all rows fit on the pages" (seed: u64, mut random: std.Tape) {
    let rows = random.pick(1000)
    assert page_count(rows) * 25 >= rows
}
```

- `(seed: u64)` runs seeds 0 to 7 by default.
- Adding `mut t: std.Tape` enables shrinking on the VM engine. The example
  above shrinks from 535 rows to 1 and prints a `--replay bt1_..` token.
- Draw values with `t.pick(n)`, `t.draw<T>()`, `uint_span(lo, hi)`,
  `vec(max, elem)`.
- Inside an ordinary test, `verify.property(seed: 494, trials: 200) { mut t => .. }`
  does the same with explicit control. Add `verify` under `test_deps`.

## `blood test` flags

| Flag | Effect |
|---|---|
| `TARGET...` | A non-test file runs its sibling tests plus one-hop callers |
| `-k TEXT`, `--list` | Filter by name; list without running |
| `--all-reaching` | Widen past the 500-test cap |
| `--seed S`, `--seeds COUNT` or `START:COUNT` | Choose or sweep seeds |
| `--fuzz N` or `Ns` | Search N candidates, or for N seconds (VM) |
| `--replay TOKEN` | Replay a shrunk failure |
| `--engine vm\|native` | Tape parameters and fibres need `vm` |
| `--dev` (default), `--release`, `--guard` | Build mode |
| `--trace TEST` | One VM case with frames and the last 256 events |
| `--show-output`, `--slowest N`, `--failed`, `--last` | Reporting |
| `--timeout SEC` | Per-test limit |
| `--update` | Rewrite snapshot expectations; **this edits source files** |

Exit status `2` means no test matched. The runner caches results and reruns
only tests whose inputs changed; a `cached=N` count in the summary is normal.

## Deterministic concurrency

```blood
test "the faster replica responds first" {
    provide { std.tasks.Tasks.Deterministic } {
        let source = race {
            { std.tasks.sleep(std.time.millis(40))?; "primary" },
            { std.tasks.sleep(std.time.millis(10))?; "replica" },
        }
        assert source == "replica"
    }
}
```

Run timing-sensitive tests with `--engine vm`. On the native engine,
deterministic forks run inline, so the first `race` arm can win against a
shorter sleep and `SimClock` skips sleeps.

## Model checking with `pkg/verify`

- Describe a finite model as `Model<S, A>` with `init`, `actions`, `step`
  (returning `Option<S>`) and `check`.
- Bind it once: `let sp = verify.spec<M, S, A>(model)`.
- Drivers: `explore` (safety over all reachable states), `liveness`,
  `conform` (model versus a real `Sut<S, A>`), `linearizable`.
- The plain drivers assert `.Proved`. The `try_*` forms return a `Proof<A>`
  (`.Proved`, `.Bounded`, `.Sampled`, `.Violated`, `.Unknown`) and assert
  nothing: call `proof.assert_ok()` yourself. A violation carries the
  shortest action path to the bad state.
- Mutation testing: `verify.breaks(mutant, proof, ..).assert_caught()`.

## Benchmarks and budgets

- `blood bench` runs every `pub fn bench_*(mut b: std.perf.Bencher) -> u64`.
  A benchmark may not declare `needs` or `fails`.
- Assert allocation behaviour in a test by wrapping the hot path in a private
  function marked `@budget(max_heap_allocs: 0)`.
- Details: `blood guide perf`.
