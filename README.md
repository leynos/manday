# Manday!!!!111ONEONE

*A Mandelbrot explorer that shows you the next view before you ask for it.*

Manday is a native desktop Mandelbrot zoomer written in
[Blood](https://github.com/anomalyco/blood), a young systems language with
typed effects and refinement types. It answers every scroll and drag at once,
then lets the arithmetic catch up.

![The Manday window, five times closer than the home view, with its status
panel and cross pointer](docs/images/explorer.png)

______________________________________________________________________

## Why Manday?

Fractal zoomers tend to make you wait: scroll, stare at a blur, scroll again.
Manday would rather guess.

- **It never blocks on the renderer**: each input is answered with a
  reprojection of the pictures it already has, and the exact frame follows.
- **It works ahead**: while you admire the view, it quietly renders the screens
  around you and the zooms under your pointer, ready to swap in.
- **It guesses honestly**: the protocol that decides which pixels count as real
  is model-checked, so a stale or half-finished frame is never passed off as
  the truth.

It is also a worked example of a real program in Blood, if you are curious
about the language.

______________________________________________________________________

## Quick start

### Installation

Manday runs on x86-64 Linux with AVX2. You need Clang 16 or later, Git, Make,
curl, unzip, and Blood 0.0.22:

```bash
blood=https://raw.githubusercontent.com/anomalyco/blood/v0.0.22
curl -fsSL "$blood/tools/install/install.sh" | sh -s -- --version 0.0.22
export PATH="$HOME/.blood/bin:$PATH"
```

On Fedora, add the headers that the window needs:

```bash
sudo dnf install wayland-devel fontconfig-devel freetype-devel harfbuzz-devel
```

### Basic usage

```bash
git clone https://github.com/leynos/manday.git
cd manday
make run
```

The first build fetches a few pinned dependencies into the checkout. Then
scroll to zoom, drag to move, and press `Esc` when you have had enough
infinity.

______________________________________________________________________

## Features

- Eight pixels at a time with AVX2, spread over every core
- Optimistic frames, refined to full quality as they arrive
- Zoom steps that follow the Fibonacci numbers, up to about 10¹² times
- Eight neighbouring screens and ten zooms rendered ahead of input
- Three palettes and an adjustable iteration limit
- Property tests, a model-checked protocol, refinement types and typed effects

______________________________________________________________________

## Learn more

- [Users' Guide](docs/users-guide.md) — controls, the status panel and
  troubleshooting
- [Architecture](docs/architecture.md) — how the optimist and the pedant work
  together, with diagrams
- [Testing and verification](docs/testing-and-verification.md) — what is
  proved, what is tested, and what is neither
- [Developers' Guide](docs/developers-guide.md) — building, checks and
  contributing
- [System packages](docs/system-packages.md) — what was installed on the
  development machine

______________________________________________________________________

## Licence

ISC — see [LICENSE](LICENSE) for details.

______________________________________________________________________

## Contributing

Contributions are welcome! The [Developers' Guide](docs/developers-guide.md)
lists the checks to run first and the conventions to follow.
