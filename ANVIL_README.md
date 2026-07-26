# Anvil

Anvil is a friendlier fork of [Cutter](https://github.com/rizinorg/cutter) — the
Qt/Rizin-powered reverse engineering platform. It keeps everything Cutter does
well and layers on:

- **Phosphor icon set** — a full reskin of every built-in icon
- **Rounded, modern UI** — softened corners on buttons, menus, docks, tabs,
  tooltips, and scrollbars across all bundled themes (dark / light / midnight)
- **JetBrains Mono Nerd Font** — bundled and set as the default UI + code font
- **Small animated touches** — a spinning icon on long-running actions like
  "Analyze Program", subtle hover feedback on toolbar buttons

Anvil is built on top of [Rizin](https://github.com/rizinorg/rizin) (pinned to
`v0.9.1`, the version this Cutter snapshot targets) and optionally the
[RzGhidra](https://github.com/rizinorg/rz-ghidra) decompiler.

## Quick start (Linux)

```bash
git clone --recurse-submodules https://github.com/<you>/anvil
cd anvil
./install.sh
```

That's it — the script detects your distro (Arch/Debian/Fedora), installs the
required build dependencies, builds Anvil and its bundled Rizin, then builds
and installs the RzGhidra decompiler plugin against that exact bundled Rizin
build (this last part is easy to get wrong by hand — see
[Why a custom install script?](#why-a-custom-install-script) below).

When it finishes:

```bash
./build/cutter
```

### Script options

```bash
./install.sh                  # full build: Anvil + decompiler
./install.sh --no-decompiler  # skip building the RzGhidra decompiler
./install.sh --decompiler-only  # (re)build only the decompiler, e.g. after a first run without one
./install.sh --skip-deps      # skip the distro package-manager step (if deps are already installed)
./install.sh --jobs=4         # limit parallel compile jobs (helps on low-RAM machines)
```

First build takes a while — expect **30-60+ minutes** for Anvil + bundled
Rizin, plus another **10-20 minutes** if building the decompiler, since both
compile a genuinely large amount of C/C++ from scratch. This is normal.

## Why a custom install script?

Cutter can optionally bundle its own private copy of Rizin
(`-DCUTTER_USE_BUNDLED_RIZIN=ON`) rather than using your system's installed
Rizin. This is great for consistency (you always get the exact Rizin version
Anvil was built against) but it means:

- Decompiler plugins like RzGhidra, if installed via your system package
  manager (e.g. `pacman -S rz-ghidra`), are **not** visible to Anvil — they're
  installed against your system Rizin's plugin path, not Anvil's private one.
- Building RzGhidra correctly against a bundled Rizin requires pointing both
  `CMAKE_PREFIX_PATH` *and* `PKG_CONFIG_PATH` at the bundled Rizin's install
  prefix, which isn't obvious from RzGhidra's own docs.

`install.sh` handles this automatically so you don't have to work it out by
hand.

## Building manually

If you'd rather not use the script, or want more control:

```bash
mkdir build && cd build
cmake .. -G Ninja -DCMAKE_BUILD_TYPE=Release -DCUTTER_USE_BUNDLED_RIZIN=ON
ninja
```

To add the decompiler afterwards:

```bash
git clone --depth 1 --recurse-submodules --shallow-submodules \
    https://github.com/rizinorg/rz-ghidra
cd rz-ghidra && mkdir build && cd build

PKG_CONFIG_PATH=<path-to-anvil>/build/Rizin-prefix/lib/pkgconfig \
cmake .. -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH=<path-to-anvil>/build/Rizin-prefix \
    -DCMAKE_INSTALL_PREFIX=<path-to-anvil>/build/Rizin-prefix \
    -DBUILD_CUTTER_PLUGIN=OFF

ninja && ninja install
```

## Platform support

| Platform | Status |
|---|---|
| Linux | Supported (Arch, Debian/Ubuntu, Fedora via `install.sh`) |
| Windows | Planned |
| macOS | Planned |

## Credits

Anvil is a fork of [Cutter](https://github.com/rizinorg/cutter), built on
[Rizin](https://github.com/rizinorg/rizin). Icons from
[Phosphor Icons](https://github.com/phosphor-icons/core) (MIT). Font from
[JetBrains Mono](https://github.com/JetBrains/JetBrainsMono) via the
[Nerd Fonts](https://github.com/ryanoasis/nerd-fonts) project.

## License

Anvil inherits Cutter's license (GPL-3.0). See `COPYING` for details.
