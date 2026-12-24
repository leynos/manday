# Blood 0.0.22: release notes and provenance

Release: <https://github.com/anomalyco/blood/releases/tag/v0.0.22>, commit
`0d07ddc`, published 2026-12-24. Binary reports
`blood 0.0.22 (#22a8a91f, store vintage #97d9c993)`.

## Breaking changes since 0.0.21

**Language and `std`**

- **Cross-package `priv` field reads fail** with `sealed_field_read`. The rule
  formerly bound only `std` and the compiler; it now binds user packages too.
  Read through a `pub` accessor in the type's namespace.
- **`std.dbg_site()` may appear only directly as a site argument.** `std.dbg`
  and `std.test.expect_at` reject arbitrary `u64` site values.
- **`assert` in tests and in `std.test.Asserts` scopes routes to the built-in
  test check,** never to a custom provider.
- **`std.sys.Stat` gains `nlink: u64 = 0`.** Custom `std.sys.Fs` layers must
  report real link counts and file IDs; with the default `0`, mutable opens in
  `pkg/kv` and `pkg/bsqlite` fail with `Io`.
- New: `std.sys.Fs.read_regular_bounded_fd`, `std.sim.mem_tree_nlink`,
  `std.Ord` for `FileId`.

**Packages**

| Package | Change |
|---|---|
| `cli`, `diff`, `regex`, `ui`, `vt` | New accessors replace sealed fields: `cli.Hit.os_path`, `diff.Window.{start, a_end, b_end, base}`, `regex.Matcher.{is_anchored, has_fast_wide_class, prefilter}`, `regex.Parsed.has_text_anchor`, `ui.engine.SemTree.name_bytes`, `ui.doc.Document.text`, `vt.KittyStack.len` |
| `bsqlite` | `ShmMap` sealed; use `ShmMap.len` and `ShmMap.load_u32_le`. Rejects hard-linked `-shm`, `-wal`, `-journal` sidecars |
| `regex` | `PatternInfo` gains five required fields: `mixed_anchor`, `has_lazy`, `has_choice`, `has_multiline`, `captures` |
| `quic` | Declares `.Fs`; consumers grant `caps: [.Net, .Clock, .Fs]` |
| `tls`, `quic`, `pg`, `redis`, `http` | Reject ambiguous numeric IPv4 spellings (`InvalidConfig`); `tls.looks_like_ipv4` added |
| `http` | `HpackError.WorkLimit` added; exhaustive matches must handle it |
| `git` | `git.resolve_object_path` added |
| `kv` | Rejects hard-linked writable files |
| `arrow` | Enforces materialization and metadata budgets |

**Toolchain**

- Cache format 33 to 34 and signature hash domain `b2.sig.v15` to
  `b2.sig.v16`. The first run rebuilds query caches.
- Installers verify and extract archives from a single snapshot.

## Upgrading from 0.0.21

1. `blood toolchain use 0.0.22`, then `blood pkg update`.
2. `blood check --all-errors`.
3. For each `sealed_field_read`, call the accessor listed above, or add a
   `pub` accessor to your own type.
4. Add `.Fs` to any `quic` grant.
5. Add a `WorkLimit` arm to exhaustive `HpackError` matches.
6. Give custom `Fs` layers real `nlink` values.
7. `blood lint && blood test`.

## How this skill was checked

- **Compiled and run on 0.0.22 (linux-x86_64):** everything in
  `examples/tour/`, and each row of "Verified refusals" in
  [gotchas.md](gotchas.md). `blood check` and `blood lint` report clean for
  the tour.
- **Signatures confirmed with `blood show --sig`:** `std.test.TempDir`,
  `std.test.assert_eq`, `std.Vec.{append_move, swap_remove, find_index, take}`,
  `std.mem.take`, `std.sys.Fs.write_atomic`, `std.json.decode`,
  `std.sync.Shared.with_mutex`, `std.sys.Stdio.Capture.stdout_text`.
- **Taken from upstream documentation at the tag, not executed here:**
  concurrency (`scope`, `fork`, `race`), `pkg/verify` model checking, FFI,
  `pkg/ui`, linear-type rules, manifest capability grants, `blood bench` and
  `blood profile`, runtime trap codes, macOS, arm64 and Windows behaviour.
  Confirm these against `blood guide <topic>` before relying on them.

## Upstream material

The repository ships its own agent skill at `skills/blood/` (a dense
compiler-contributor reference of roughly 100 kB with generated `std`
signatures and a full diagnostic table in `references/errors.md`). Consult it
for exhaustive detail; note that its header at this tag still reads "the
`v0.0.21` snapshot". The guide cards under `docs/guide/` are the source for
`blood guide`.

## Keeping this skill current

Blood has shipped patch releases days apart. When the pinned toolchain moves:

1. Read the new release's `UPGRADE.md` asset.
2. Run `blood test` in `examples/tour/` on the new compiler.
3. Re-run the refusal table and update any message that changed.
4. Update the version in `SKILL.md` and rename this file.
