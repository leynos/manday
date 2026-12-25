# Developers' guide

## Checks

Run these before every commit:

```bash
make check lint test
```

After a change to `desk`, `render` or `session`, run `make schedules` as well. It
needs [Bloom](https://github.com/leynos/bloom); see
[Schedule exploration](testing-and-verification.md#schedule-exploration).

`make build` produces `./manday`. The first run of any target calls `make deps`,
which downloads wgpu-native and checks its SHA-256, and checks out Blood's own
`ui`, `abi` and `verify` packages at a pinned commit. They are used, unmodified,
as workspace members because Blood 0.0.22 cannot compile `ui` as a fetched
dependency on Linux
([anomalyco/blood#229](https://github.com/anomalyco/blood/issues/229)).

## Where to look

- [Architecture](architecture.md) explains the modules and how they work
  together.
- [Testing and verification](testing-and-verification.md) explains what is
  checked, how, and what is not.
- `app/src/` holds the code. Tests sit beside it in `*_tests.blood` files.

## Conventions

- Leave no lint findings, advice included.
- Give new limits a refinement type rather than a comment.
- Keep `session` free of effects, so that it can be model-checked.
- When the protocol changes, change its model first.
- Record system packages that you install in
  [system-packages.md](system-packages.md).
