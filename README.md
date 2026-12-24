# Manday

A Mandelbrot set explorer in [Blood](https://github.com/anomalyco/blood) 0.0.22, drawn in a native
window. It iterates eight pixels at a time with AVX2, spreads rows over every core, and answers
input before the renderer has caught up.

## Run it

You need Blood 0.0.22 on `PATH`, Clang 16 or later, and on Fedora these headers:

```sh
sudo dnf install wayland-devel fontconfig-devel freetype-devel harfbuzz-devel
make run
```

The first build downloads wgpu-native, which Blood's window host links against, into `.deps/`.
[docs/system-packages.md](docs/system-packages.md) records what was installed on the development
machine.

| Input | Action |
| --- | --- |
| Wheel, `+`, `-` | Zoom; the wheel zooms on the pointer |
| Drag, arrow keys | Move |
| Double-click | Zoom in four times |
| `[`, `]` | Halve or double the iteration limit |
| `P` | Next palette |
| `R` | Reset the view |
| `H` | Hide or show the panel |
| `Esc` | Quit |

## How it works

Every input opens a new *generation* and gets an immediate answer: the last real picture,
reprojected into the new view. A worker then renders the real one speculatively, and its result is
committed only if its generation is still current. Work that has been overtaken stops within a row
and is thrown away. If a full frame should take longer than 50 ms, coarser stages (1/8, 1/4 and
1/2 resolution) fill in first.

| File | Holds |
| --- | --- |
| `app/src/viewport.blood` | View arithmetic over refinement types |
| `app/src/kernel.blood` | The escape-time iteration, as a `Kernel` service with a SIMD layer |
| `app/src/session.blood` | The optimistic protocol, without pixels, threads or clocks |
| `app/src/render.blood` | Parallel rendering and the reprojected guess |
| `app/src/app.blood` | Input handling and drawing |
| `app/src/main.blood` | The loop between the window and the worker |

**Refinement types** bound the zoom, centre, window size, iteration limit and sample step. Zoom
stops at a visible height of 2e-12, close to where `f64` can no longer tell neighbouring pixels
apart.

**Effects** name what each part touches. Rendering `needs { Tasks, Clock, Kernel }`; `main` supplies
the thread pool, real clock and SIMD kernel, while tests swap in deterministic tasks, a fixed clock
and the scalar kernel.

## Verification

```sh
make check lint test
```

- **Property tests** check, among other things, that the SIMD kernel matches the scalar one bit for
  bit, that zooming keeps the point under the pointer still, and that no input, NaN included, can
  push a view outside its refinements.
- **Model checking** explores every state of the protocol for up to three inputs at any moment. It
  proves that the window never presents stale or half-finished pixels as real, and that the
  picture becomes sharp, and stays so, once input stops.
- **Conformance** drives the real `Session` along every edge of that model.
- **Mutants** confirm that the checker notices when the protocol's rules are removed.

The model covers `Session` and an abstract worker. The threads, channels and window host themselves
are exercised by tests, not proved.
