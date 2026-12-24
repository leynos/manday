# Gotchas, refusals and traps (v0.0.22)

Offline equivalent: `blood guide traps`. The messages quoted under "Verified
refusals" come from running the 0.0.22 linux-x86_64 compiler.

## Verified refusals

| You wrote | Compiler says | Fix |
|---|---|---|
| `let mut i: u64 = 0` | `old_syntax`: `let mut` was removed | `let i: u64 = 0` |
| `x as u64` | `syntax_error`: no `as` cast operator | `x.to_u64()` |
| `std::u64::MAX` | `syntax_error`: a path uses dots | `std.u64.MAX` |
| `a + b` on `str` | `invalid_operator` | `"${a}${b}"`, or `s.push(b)` on an owned copy |
| `/* note */` | `syntax_error`: no block comments | `//` per line |
| `Some(1)` as an expression | `unbound_name: Some` | `.Some(1)` or `Option.Some(1)` |
| `v.len` | `unknown_field` | `v.len()` |
| `let count = 3` then only `"${count}"` | `untyped_literal` | `let count: u64 = 3` |
| `let t = (1, "x")` | `type_mismatch`: type still open | `let t: (u64, str) = (1, "x")` |
| `bump(n)` where `bump(mut n: u64)` | `convention_mismatch` | `bump(mut n)` |
| `v.push(1)` on a read parameter | `cannot_mutate_immutable_borrow` | Declare `mut v: Vec<u64>` |
| Use after `sink(move v)` | `use_after_move` | Clone before the move, or reorder |
| `let w = v[0]`, then `v.push(..)`, then use `w` | `live_view` | Finish with `w` first, or `v[0].clone()` |
| `g()?` with no `fails` row | `unhandled_failure` | Add `fails { E }`, or `catch`, or `??` |
| `std.sys.Clock.now()` with no `needs` | `service_wiring` | Add `needs { std.sys.Clock }` |
| `match k { .A => 1 }` with variant `B` | `non_exhaustive_match` | Add the arm or `_ =>` |
| `101` where `u64 where self <= 100` is expected | `contract_violation_static` | Fix the literal, or `T.check(n)` |
| `let g = { x => x + 1 }` | `unsupported closure: a closure is second-class` | Pass the literal at the call |

Reading diagnostics:

- The bracketed stage tells you the layer: `[load]` is the parser, `[check]`
  the type and effect checker, `[access]` the ownership checker.
- `[lower] unsupported construct: callee_facts` is an echo of an earlier
  refusal. Fix the first diagnostic and re-run.
- A syntax error stops its file at the first refusal. Expect one per run.
- `blood show --sig` still prints closure types in the legacy pipe form
  (`f: |mut T| -> R`). Read them; write `(mut T) -> R`.

## Semantics that differ from Rust

- **Integer conversions wrap silently.** With `let n: i64 = -4`, `n.to_u64()`
  is `18446744073709551612`, with no trap. Clamp before narrowing.
- **Arithmetic traps in release builds too.** Hash and checksum code needs
  `@overflow(wrap)` or `wrapping_*`.
- **`Vec.get(i)` and `Map.get(k)` clone and fail `NotFound`.** `v[i]` borrows
  and traps `bounds_check`. `get_view` borrows and returns `Option`;
  `get_cloned` clones and returns `Option`.
- **`for x in xs` borrows.** `for x in move xs` consumes.
- **`match` copies enum payloads.** Do not rely on it to keep a secret in
  place; use a flat non-`Copy` struct or `std.crypto.Secret`.
- **`defer` does not run on a trap.** Only structured exits unwind.
- **`s.trim()` returns an owned copy,** an exception to the edit-in-place
  convention that `xs.sort()` follows.
- **`Map` keeps insertion order until the first `.remove`.** Use
  `shift_remove` or `std.OrderedMap` to keep it.
- **`Map`, `Set` and `OrderedMap` are unseeded.** Untrusted keys can degrade
  them; use `std.SecureMap<K, V>` at trust boundaries.
- **`std.os.args()[0]` is the first argument,** not the program name.
- **`st.len` on `std.sys.Stat` is a field;** everywhere else `.len()` is a
  method.
- **`&` binds tighter than `==`.** `f & 3 == 2` means `(f & 3) == 2`.
- **`"$user.name"` interpolates `user` only.** Write `"${user.name}"`.
- **Field `priv` is package-scoped for reads from v0.0.22.** Cross-package
  reads are `sealed_field_read`.

## Runtime traps

A trap is a bug report, never control flow. Built programs exit 101; a native
`blood test` prints `blood trap: <code>` and exits 1.

| Code | Cause |
|---|---|
| `integer_overflow`, `shift_out_of_bounds`, `division_by_zero` | Checked arithmetic |
| `bounds_check` | `v[i]` or a slice out of range |
| `utf8_boundary` | `s[a..b]` off a character boundary |
| `requires_violation`, `ensures_violation` | Broken contract; `requires` blames the caller |
| `assertion_failed` | `assert` |
| `step_budget_exceeded`, `heap_budget_exceeded`, `buffer_copy_budget_exceeded` | `@budget` |
| `empty_read`, `use_after_free`, `double_free`, `change_under_view` | Run-time ownership checks; upstream documents known gaps in the static checker |

## CLI surprises

- `blood test` exits 2 when nothing matches, and checks only what the
  selected tests reach. Run `blood check` before declaring work done.
- A bare name that selects more than 500 tests needs `--all-reaching`.
- `blood test --update` rewrites source files.
- `--frozen` needs a previously accepted `blood check`.
- `--seeds` refuses plain (unseeded) tests named explicitly.
- The first run after an upgrade to 0.0.22 rebuilds the query cache.
- Tape parameters and fibres need `--engine vm`.

## Things Blood lacks today

- Imports, `use`, glob re-exports.
- `as` casts, operator overloading beyond `Eq` and `Ord`, `usize`, a `char`
  type.
- First-class closures: none in locals, fields or return values. Model stored
  behaviour as an enum plus a `match`, a `trait`, or a service.
- `Vec.iter()`, `Map.iter()`, `Vec.first()`, `Vec.last()`. Use `for`,
  `for_each`, `get_view(0)`.
- Range and slice patterns; positional `..` in variant patterns.
- Guaranteed tail calls.
- `String` / `Substring`: use `str`, `view str`, `std.bytes.Bytes`.
- A central package registry.
- Implicit sharing: `Box<T>` owns one value; sharing means `Shared<T>`.

## Review checklist for Blood changes

1. Does every new item say `pub` or `priv`?
2. Does each function need the narrowest services it can, and does only
   `main` or a test call `provide`?
3. Does any `catch` swallow a failure silently?
4. Does any `.get(..)`, `.keys()`, `.slice(..)` or `.clone()` copy where a
   view would do?
5. Does every linear acquisition have a `defer` or `errdefer` on the next
   line?
6. Does any `to_*()` narrow a value that could be out of range?
7. Does hashing or modular arithmetic carry `@overflow(wrap)`?
8. Do untrusted keys land in `std.SecureMap`?
9. Do `blood check`, `blood lint` and `blood test` all pass?
10. Does the manifest pin `toolchain`, and do dependency `caps` grant only
    what the dependency needs?
