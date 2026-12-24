# System packages installed for this project

A record of changes made to the development machine. Each entry is one `dnf` transaction, so
`sudo dnf history undo <id>` reverses it.

## 2026-12-24, transaction 104 (Fedora 43)

```sh
sudo dnf install wayland-devel fontconfig-devel freetype-devel harfbuzz-devel xdotool
```

| Package | Version | Why |
| --- | --- | --- |
| `wayland-devel` | 1.26.0-1 | Headers for the window host in Blood's `ui` package |
| `fontconfig-devel` | 2.17.0-5 | Text in `ui` |
| `freetype-devel` | 2.13.3-4 | Text in `ui` |
| `harfbuzz-devel` | 11.5.1-2 | Text in `ui` |
| `xdotool` | 3.20211022.1-9 | Drives the window in manual tests under Xvfb |

`dnf` also upgraded `fontconfig` from 2.17.0-3 to 2.17.0-5, and pulled in these dependencies:
`brotli`, `brotli-devel`, `bzip2-devel`, `cairo-devel`, `glib2-devel`, `graphite2-devel`,
`harfbuzz-cairo`, `libXext-devel`, `libXrender-devel`, `libblkid-devel`, `libffi-devel`,
`libmount-devel`, `libxdo`, `lzo-devel`, `lzo-minilzo`, `pixman-devel` and
`sysprof-capture-devel`.

## Not from dnf

Fedora does not package wgpu-native. `make deps` downloads v29.0.1.1 from its GitHub release into
`.deps/`, inside this repository, and checks its SHA-256. Nothing goes into `/usr/local`.
