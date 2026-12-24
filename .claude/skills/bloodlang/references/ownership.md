# Ownership and memory (v0.0.22)

Offline equivalent: `blood guide ownership`. Formal rules live upstream in
`docs/features/ownership-spec.md`.

## Model

One writer or many readers, checked at compile time, with no lifetime
annotations. The checker tracks each view's **origins** (the places it
borrowed from) and ends a loan at the holder's last use.

| Word | Meaning |
|---|---|
| Owner | Frees the value. `.clone()` duplicates it. |
| View | Read-only borrow: `let w = v[0]`, `view T`, `view str`, `[T]`. |
| Holder | Whatever keeps a view: a local, a `view T` field, a `Vec<view T>`, a return value. |

Nothing counts references implicitly and nothing copies on write. Only
`Shared<T>`, `Channel<T>`, `Sink<T>` and `std.sys.Waker` use atomic counts,
and they say so in their types.

## Access modes

| Parameter | Call site | Meaning |
|---|---|---|
| `x: T` | `f(x)` | Read borrow |
| `mut x: T` | `f(mut x)` | Exclusive borrow; the callee may write |
| `move x: T` | `f(move x)` | The callee takes ownership |

- A dot-call receiver supplies `mut` itself: `v.push(x)`.
- Sinks store by `move`: `Vec.push`, `Map.insert`.
- A local's last use moves it for free. Clone only when two owners must exist.
- Destructure an owner with `let File { fd, .. } = move f`.

## Rules the checker enforces

| Rule | Diagnostic |
|---|---|
| Declare `mut` to write a parameter | `cannot_mutate_immutable_borrow` |
| Repeat `mut` / `move` at the call | `convention_mismatch` |
| A read parameter cannot be stored, returned as an owner, or moved | `moved_read_param` |
| A moved value stays gone until you reassign it | `use_after_move` |
| A live view blocks writes and moves of its lender (sibling fields stay writable) | `live_view` |
| Two arguments of one call cannot alias when one is `mut` | `call_aliases`, `aliased_call_arguments` |
| `for x in mut xs` forbids touching `xs` in the body | `aliased_loop_source` |
| Copy out of an element; never move out of an index | `move_from_index` |
| A view of a local cannot escape the function | `view_escapes` |
| An arena slice stays inside its `provide { std.mem.Arena }` block | `region_escape_return` |
| A `linear` value must be consumed exactly once | `linear_not_consumed` |
| A `mut` place must be full at exit | `mut_place_empty` |

`rows[i].n = 5` writes in place. `let r = rows[i]` takes a view, which then
blocks `rows.push(..)` until `r`'s last use.

## Returning borrows

```blood
fn longer(a: str, b: str) -> view str {
    if a.len() >= b.len() { a } else { b }
}
```

The returned view carries the origins of both parameters. Add `from { a }` to
a signature to state the ceiling explicitly when inference is ambiguous
(bodiless trait and service operations with several possible lenders need it).

- Plain `-> str` returns an owner; `-> view str` lends.
- To return an owner built from a borrowed parameter, take the parameter by
  `move` or call `.clone()`.
- `Vec<str>` never holds views. `Vec<view str>` does (`std.text.split_views`).

## The clone ladder

Climb only as far as you must.

1. **Borrow:** `v[i]`, `v.get_view(i)`, `m.get_view(k)`, `view_of()`,
   `s[a..b]`.
2. **Move** into the single consumer.
3. **Own:** `.to_owned()` on a view, `.to_vec()` on a slice, `.clone()` on an
   owner.

Hidden clones to avoid:

| Clones | Prefer |
|---|---|
| `v.get(i)`, `m.get(k)`, `m.lookup(k)` | `v.get_view(i)`, `v[i]`, `m.get_view(k)` |
| `Vec.slice(v, a, b)` | `v.view_of()[a..b]` |
| `m.keys()`, `m.values()`, `m.entries()` | `keys_view()`, `values_view()`, `for_each`, `into_entries()` |
| `Vec.append_cloned(mut v, more)` | `Vec.append_move(mut v, move more)` |
| `v.filter(k)`, `v.find(p)` | `v.retain(k)`, `v.find_index(p)` |

`to_str()` already returns an owner; a following `.clone()` is waste.

## Moving out of containers

No `move v[i]` exists. Use:

- `std.mem.take(mut x)` and `std.mem.replace(mut x, move v)` for slots.
- `std.Vec.take(mut v, i)` and `std.Vec.replace(mut v, i, move x)` for
  elements.
- `v.pop()`, `v.remove(i)` (keeps order), `v.swap_remove(i)` (does not).
- All of these except `std.mem.take`/`replace` fail `NotFound` on a miss, so
  they need `?`, `??` or a `catch`.
- A field may move out alone; refill it before using the whole struct again.

## Linear types

A `linear` type must be consumed exactly once, by a function that takes it by
`move`. Linear in `std`: `std.os.Fd`, `DirFd`, `Task<T, E>`, `Shared<T>`,
`Mutex<T>`, `Channel<T>`, `std.test.TempDir`.

```blood
let fd: std.os.Fd = std.sys.Fs.open(path, std.sys.OpenHow.Truncate)?
defer std.sys.Fs.close_quiet(move fd)
```

- Pair every acquisition with `defer` (always) or `errdefer` (failure only)
  on the next line.
- Only the type's home package and namespace may construct or destructure a
  linear type (`privacy_violation` elsewhere). Expose `pub` constructors and
  consuming functions.
- `Option<linear T>`: `if x is .Some(v)` borrows a named local; write
  `if move x is .Some(v)` or `let .Some(v) = x else { .. }` to consume it.
- Containers of linear values: `Vec.new_linear<T>()`, `push_linear`,
  `pop_linear`, `Vec.drain_with(move v) { move x => .. }`.

## Sharing across tasks

- `std.sync.Shared<T>`: linear, atomically counted. `Shared.new(v)`,
  `x.share()` inside `fork { .. }`, `Shared.release(move x)`.
- `Shared.new_mutex(v)` with `Shared.with_mutex(s) { mut v => .. }`, released
  by `Shared.release_mutex(move s)`.
- `std.sync.Mutex<T>`: inline, linear, no heap. `m.with { mut v => .. }`.
  Re-entry and poisoning trap.
- `std.sync.Atomic<T>` for integers and `bool`.
- Details: `blood guide concurrency`.

## Layout facts worth knowing

- `Vec<T>` and `str` occupy 24 bytes (`{ ptr, len, cap }`); `str` stores up to
  23 bytes inline. `Box<T>` occupies 8.
- Reuse buffers with `.clear()`; it keeps capacity.
- Views never keep a buffer alive.
