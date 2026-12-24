# Users' guide

Start Manday with `make run`, or run `./manday` once it has been built. The
[README](../README.md) covers installation.

## Controls

| Input                | Action                                             |
| -------------------- | -------------------------------------------------- |
| Wheel, `+`, `-`      | Zoom on the pointer, one step at a time            |
| Drag, arrow keys     | Move                                               |
| `Shift` + arrow keys | Move to the next screen                            |
| Double-click         | Zoom in by three steps                             |
| `[`, `]`             | Halve or double the iteration limit                |
| `P`                  | Next palette                                       |
| `R`                  | Reset the view                                     |
| `H`                  | Hide or show the panel                             |
| `Esc`                | Quit                                               |

Zoom steps follow the Fibonacci numbers: 2, 3, 5, 8, 13 times and so on, counted
from where you started zooming on that point. Zooming back out over the same
point returns to exactly the view that you left.

Zooming stops at about 10¹² times, close to where 64-bit floating point can no
longer tell neighbouring pixels apart.

## The status panel

The first line reads, for example:

```text
5.0x   478 iterations   full   31.0 ms   ahead 18/18
```

- **Magnification**, relative to the home view.
- **Iteration limit**. It rises with depth; `[` and `]` adjust it.
- **Quality**: `guess` for a reprojected picture, `1/8`, `1/4` or `1/2` for a
  coarse render, and `full` for the finished one.
- **Render time** of the last picture that was rendered for the window.
- **Ahead**: how many of the likely next views are ready.

The second line gives the coordinates of the centre.

## Rendering ahead

Once the view is sharp, Manday renders the eight adjacent screens. When the
pointer has rested for about 100 ms, it adds five zoom steps in and five out on
that point. This uses every core for a moment, then stops. Finished pictures
take up to 512 MiB of memory.

## Troubleshooting

- **"could not open a window"**: Manday needs a Wayland or X11 session, and a
  Vulkan driver.
- **The arrow shows on top of the cross**: Blood's Linux window host has no
  cross-shaped cursor and cannot hide the system one, so Manday draws the cross
  in the window beneath it.
