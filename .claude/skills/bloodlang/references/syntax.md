# Blood syntax and core semantics (v0.0.22)

Offline equivalent: `blood guide language`.

## Contents

- Files and namespaces
- Definitions and visibility
- Types
- Enums and variant rules
- Pattern matching
- Control flow
- Functions, generics, traits
- Closures
- Strings, characters, bytes
- Numbers and operators
- Attributes

## Files and namespaces

- Each `.blood` file belongs to one package. `namespace a.b` applies until the
  next `namespace` or the end of the file.
- No imports exist. Name things by full dotted path, or by a bare `@prelude`
  name: `Vec`, `Box`, `Option`, `Result`, `Map`, `Set`, `Ordering`, `NotFound`,
  `Eq`, `Copy`, `Shared`, `Mutex`, `Atomic`.
- Comments: `//` and `///` (doc, above a definition). `/* */` is refused.
- Omit trailing `;`. A `;` still separates two statements on one line.
- The last expression of a block is its value. Bare `return` and `break`
  yield `()`.

## Definitions and visibility

```blood
namespace shop.cart

/// A line item.
pub struct Line { sku: str, qty: u64 = 1 }     // field default

@derive(Copy, Eq) pub enum Status { Open, Paid { at: u64 } }

const MAX_LINES: u64 = 100

pub fn Line.total(l: Line) -> u64 { l.qty * 3 } // method: l.total()
```

- A function `T.f` whose first parameter is a `T` is a method. Constructors
  follow `T.new`, `T.from_*`, `T.with_capacity(n)`, `T.open`.
- `pub` exports; `priv` hides. Bare items are public today, and upstream plans
  to make bare mean private, so always write one or the other.
- A `priv` free function resolves by short name from sibling files in the same
  package and namespace. A `priv` method (`priv fn T.m`) stays in its own file.
- `priv` fields: construct, match, mutate and take `mut` borrows only at the
  type's home (same package, same namespace or a companion on the type). Plain
  reads work anywhere in the declaring package. **From v0.0.22, reading another
  package's `priv` field is `sealed_field_read`:** call a `pub` accessor.
- One name per package: `p.helper` may exist once, whatever its visibility
  (`duplicate_definition`).

## Types

| Kind | Spelling |
|---|---|
| Integers | `u8 u16 u32 u64`, `i8 i16 i32 i64` (no `usize`) |
| Floats, bool | `f32`, `f64`, `bool` |
| Text | `str` (owned UTF-8), `view str` (borrowed) |
| Slices, arrays | `[T]`, `mut [T]`, `[T; N]` |
| Collections | `Vec<T>`, `Map<K, V>`, `Set<T>`, `std.OrderedMap<K, V>`, `std.VecDeque` |
| Heap box | `Box<T>` (one owner; `.view()`, `.set(x)`, `.take()`) |
| Sum types | `Option<T>`, `Result<T, E>` |
| Tuples | `(A, B)`, fields `.0`, `.1` |
| Borrow | `view T` |
| Bytes | `std.bytes.Bytes` (growable buffer), `b"AB\x00"` is `[u8; 3]` |

- Struct literals: `Row { n: 5 }`, update `Row { n: 6, ..old }` (moves the
  non-`Copy` fields out of `old`), shorthand `Row { next, n: 0 }`.
- A struct cannot contain itself inline; break the cycle with `Vec` or `Box`.
  Enums may recurse.
- Refinement: `type Percent = u64 where self <= 100`. The checker proves
  literals and guarded values (`if n <= 100 { .. }`); a literal that breaks the
  rule is `contract_violation_static`. Elsewhere `Percent(n)` traps and
  `Percent.check(n)` returns `Option<Percent>`. Refinements also shrink
  layout: `Option<Month>` over a 1..=12 `u8` fits in one byte.
- Ownership kind is part of the declaration: `@derive(Copy)` types copy
  bitwise; `linear struct` / `linear enum` values must be consumed exactly
  once; everything else is affine (move or `.clone()`).

## Enums and variant rules

```blood
enum Shape { Pt(u64, u64), Circle { r: u64 }, Note { tag: str, score: u64 }, Empty }
```

- Positional: `Shape.Pt(3, 4)` or `.Pt(3, 4)`.
- **A sole named field sits at position 0:** `.Circle(2)`, `.Some(x)`,
  `.Ok(v)`, `.Err(e)`.
- Several named fields keep braces: `.Note { tag: "ok", score: 1 }`.
- Units take nothing: `.Empty`, `.None`.
- Use the leading dot where the expected type is known; otherwise qualify:
  `Option.Some(x)`, `Option<u64>.None`.

## Pattern matching

```blood
if x is .Some(v) { use(v) }
if r is .Ok(v) && v > 0 { .. }          // keep `is` on the left of &&
let .Some(v) = x else { return }
while step() is .Some(v) { .. }
match x {
    .Some(v) if v > 0 => v,
    .Some(_) => 0,
    .None => 0,
}
```

- `match` must cover every case (`non_exhaustive_match`); `_ =>` covers the
  rest. Arms separate with commas or newlines.
- `k is .A | .B` joins alternatives. `Row { a, .. }` skips fields. Positional
  patterns name every field: write `.Pt(a, _)`, never `.Pt(a, ..)`.
- No range patterns and no slice patterns. Integer alternatives work
  (`1 | 2 | 3 => ..`).
- Guards only read: no assignment, move, `fail`, `defer` or service call
  (`invalid_pattern_guard`).
- `is` binds tighter than `??`: write `(a ?? .None) is .Some(_)`.
- Hand an owned value to the arms with `match move x { .. }`.

## Control flow

```blood
for i in 0..n { }        // exclusive; 1..=n is inclusive
for x in xs { }          // borrow each element
for x in mut xs { }      // edit in place; do not touch xs inside the body
for x in move xs { }     // consume the Vec
while cond { }

fn sum_to(n: u64) -> u64 {
    loop (i: u64 = 0, acc: u64 = 0) {
        if i > n { break acc }
        continue(i + 1, acc + i)
    }
}
```

- `if` and `match` are expressions. `break value` gives a loop its value.
  A `for` may carry an `else` for the nothing-found case.
- A stateful `loop` ends every path in `continue(..)` (all state, in order:
  `loop_arity_mismatch`) or `break`. A loop with no `break` or `return` is
  `infinite_loop_without_type`.
- Blood guarantees no tail calls. Write `loop` + `continue(..)`.
- Comprehension: `[e.name.clone() for e in entries if e.ok]`.
- `Vec` and `Map` have no `.iter()`. Use `for`, `for_each`, `map`, `filter`,
  `fold`, `retain`. `for x in map` is refused: use `m.for_each { k, v => .. }`.

## Functions, generics, traits

```blood
fn halve(n: u64) -> u64 requires n % 2 == 0 ensures { r => r * 2 == n } { n / 2 }

fn biggest<T: std.Ord + std.Copy>(move a: T, move b: T) -> T {
    match a.cmp(b) { .Less => b, _ => a }
}
```

- Order: parameters, `-> Return`, `needs { .. }`, `fails { .. }`, then
  `requires` / `ensures`.
- Type arguments infer from arguments and the expected type. Write
  `Vec.with_capacity<Line>(8)` only when nothing else fixes them.
- Plain `<T>` on a `fn`, `impl` or `trait` requires `Discard`, so it rejects
  linear values. Write `<T: ?Discard>` to accept them. `struct` and `enum`
  headers carry no implicit `Discard`.
- `==`/`!=` dispatch through `std.Eq`; `< <= > >=` through `std.Ord`. No other
  operator overloads exist.
- Never write `impl` for the structural traits (`std.Clone`, `std.Copy`,
  `Discard`, `std.Storable`, `std.Portable`, `std.Shareable`): the compiler
  decides them from the type's parts. `@derive(Clone)` is refused.

## Closures

Closures are second-class: pass the literal directly at a call. Storing one
in a local or a field is `second_class_closure`.

```blood
xs.filter { x => x.ok }
v.sort_by { a, b => b.n.cmp(a.n) }
v.sort_by { (a: Row, b: Row) -> Ordering => b.n.cmp(a.n) }
retry() { refresh() }           // zero-argument trailing closure
schedule({ => refresh() })      // zero-argument, in argument position
fn twice<T>(x: T, f: T -> T from { f }) -> T { f(f(x)) }
```

- Types: `A -> B` (one read-borrowed parameter, right-associative), `() -> R`,
  `(A, B) -> R`, `(mut T) -> R`, `(move T) -> R`; then optional
  `from { .. }`, then `fails E`. `fn(A) -> B` is a function pointer.
- In `if`, `while`, `for` and `match` headers, parenthesize a trailing
  closure: `if (xs.any { x => x > 0 }) { .. }`.
- A newline before `{` does not attach a trailing closure.
- A closure literal cannot name its own failures. It may `fail` or `?` only
  when the callee's parameter type forwards `fails E`.
- Legacy pipe closures (`|x| ..`) still parse; do not write new ones.

## Strings, characters, bytes

- Interpolate with `$name` and `${expr}`; the type needs `Show`. `"$user.name"`
  means `user` followed by the text `.name`: write `"${user.name}"`. `$$` is a
  literal dollar.
- Raw strings: `r"..."`, `r#"..."#`. Block strings: `"""` with a newline after
  the opener; they still interpolate.
- No `+` on `str` (`invalid_operator`). Append in place with `s.push(t)`,
  `std.text.push_u64(mut s, n)`.
- Character literals (`'\n'`, `','`) are ASCII integers typed by their slot:
  `let c: u8 = 'a'`. There is no `char` type and no `b'x'`.
- Slicing `s[a..b]` returns a view and traps off a UTF-8 boundary. Keep an
  owned copy with `s[a..b].clone()`.
- `str`, `Vec<T>`, arrays and `Bytes` auto-borrow to `[T]` / `[u8]` parameters.
- `Fs.read_text` fails `Malformed` on invalid UTF-8; use `Fs.read` and
  `std.text.from_utf8_lossy` for untrusted bytes.
- More: `blood guide bytes` (Reader/Writer, framing, `bind.Pack`).

## Numbers and operators

- `+ - *`, unary `-`, shifts past the width and `/ 0` trap in **every** build
  mode (`integer_overflow`, `shift_out_of_bounds`, `division_by_zero`).
- Opt out with `@overflow(wrap)` on a function, or call `wrapping_add`,
  `checked_add`.
- **Integer `to_*()` conversions never trap; they wrap.** With
  `let n: i64 = -4`, `n.to_u64()` is `18446744073709551612`. Clamp first:
  `std.num.max(n, 0).to_u64()`. Float-to-integer saturates, and NaN gives 0.
- Comparisons and shifts widen a narrower unsigned operand; other binary
  operators need matching types.
- Precedence, tightest first: unary, `* / %`, `+ -`, `<< >>`, `&`, `^`, `|`,
  comparisons, `== !=`, `is`, `&&`, `||`, `??`, `=`. Note that `&` binds
  tighter than `==`, unlike C.
- `/` truncates toward zero; `%` takes the left operand's sign.
- Omit suffixes when a slot fixes the type (`x + 1`); otherwise `5u64`.
  Digit separators: `16_777_216`.

## Attributes

| Attribute | Effect |
|---|---|
| `@derive(Copy, Eq, Ord, Hash, Show, Default)` | Core impls |
| `@derive(std.Json)`, `cli.Command`, `http.Api`, `sql.Row`, `bind.Pack`, `abi.C`, `std.SoA` | Generated code from first-party derives |
| `@overflow(wrap)` | Wrapping arithmetic for one function |
| `@budget(max_steps:, max_heap_allocs:, max_buffer_copies:)` | Trap when a function exceeds a budget; put it on a test wrapper |
| `@inline`, `@inline(always)`, `@inline(never)`, `@cold` | Inlining hints |
| `@align(128)`, `@repr(C)`, `@repr(transparent)` | Layout |
| `@export("name")`, `@c_fn`, `@target(os: ..)` | FFI and target gating (`blood guide ffi`) |

`region` and `recur` remain reserved words: spell an identifier `r#region`.
