#!/usr/bin/env bash
#
# Anvil install script
# Builds Anvil (a Cutter/Rizin fork) from source, including the RzGhidra
# decompiler plugin, matched correctly against Anvil's bundled Rizin build.
#
# Usage:
#   ./install.sh                 # build Anvil + RzGhidra decompiler
#   ./install.sh --no-decompiler # build Anvil only, skip RzGhidra
#   ./install.sh --jobs 4        # limit parallel build jobs (helps on low-RAM machines)
#
set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
ANVIL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${ANVIL_DIR}/build"
RIZIN_PREFIX="${BUILD_DIR}/Rizin-prefix"
GHIDRA_WORKDIR="${ANVIL_DIR}/.rz-ghidra-src"
INSTALL_DECOMPILER=1
NINJA_JOBS=""
SKIP_DEPS=0
DECOMPILER_ONLY=0

for arg in "$@"; do
    case "$arg" in
        --no-decompiler) INSTALL_DECOMPILER=0 ;;
        --skip-deps) SKIP_DEPS=1 ;;
        --decompiler-only) DECOMPILER_ONLY=1 ;;
        --jobs=*) NINJA_JOBS="${arg#*=}" ;;
    esac
done

log()  { printf "\033[1;36m[anvil]\033[0m %s\n" "$1"; }
warn() { printf "\033[1;33m[anvil]\033[0m %s\n" "$1"; }
err()  { printf "\033[1;31m[anvil]\033[0m %s\n" "$1" >&2; }

# ---------------------------------------------------------------------------
# 1. Detect distro and install build dependencies
# ---------------------------------------------------------------------------
install_deps() {
    log "Detecting package manager..."
    if command -v pacman >/dev/null 2>&1; then
        log "Arch-based system detected. Installing dependencies via pacman..."
        sudo pacman -S --needed --noconfirm \
            cmake ninja meson pkgconf base-devel \
            qt6-base qt6-svg qt6-tools git
        if [ "$INSTALL_DECOMPILER" -eq 1 ]; then
            log "Note: we build RzGhidra from source against Anvil's own bundled"
            log "Rizin, so the system 'rz-ghidra' package is NOT used here even"
            log "if installed - that package only helps system Cutter, not Anvil."
        fi
    elif command -v apt >/dev/null 2>&1; then
        log "Debian/Ubuntu-based system detected. Installing dependencies via apt..."
        sudo apt update
        sudo apt install -y \
            build-essential cmake meson pkgconf libzip-dev zlib1g-dev \
            qt6-base-dev qt6-tools-dev qt6-tools-dev-tools \
            libqt6svg6-dev libqt6core5compat6-dev libqt6svgwidgets6 \
            qt6-l10n-tools ninja-build git
    elif command -v dnf >/dev/null 2>&1; then
        log "Fedora-based system detected. Installing dependencies via dnf..."
        sudo dnf install -y \
            cmake ninja-build meson pkgconf gcc gcc-c++ \
            qt6-qtbase-devel qt6-qtsvg-devel qt6-qttools-devel git
    else
        err "Could not detect a supported package manager (pacman/apt/dnf)."
        err "Please install manually: cmake, ninja, meson, pkg-config, a C/C++"
        err "compiler, and Qt6 (Core, Widgets, Gui, Svg, Network, SvgWidgets,"
        err "Core5Compat, Tools), then re-run with the '--skip-deps' flag."
        exit 1
    fi
}

# ---------------------------------------------------------------------------
# 2. Fix mtime issues that can confuse Ninja after a fresh checkout/extraction
# ---------------------------------------------------------------------------
normalize_timestamps() {
    log "Normalizing file timestamps (avoids a known Ninja 'manifest dirty' issue)..."
    find "$ANVIL_DIR" -not -path "*/.git/*" -exec touch {} + 2>/dev/null || true
}

# ---------------------------------------------------------------------------
# 3. Configure + build Anvil (which bundles and builds Rizin automatically)
# ---------------------------------------------------------------------------
build_anvil() {
    log "Configuring Anvil (this also configures the bundled Rizin build)..."
    mkdir -p "$BUILD_DIR"
    cd "$BUILD_DIR"
    cmake .. -G Ninja -DCMAKE_BUILD_TYPE=Release -DCUTTER_USE_BUNDLED_RIZIN=ON

    log "Building Anvil + bundled Rizin (this compiles a lot of C/C++ and"
    log "will take a while - 30-60+ minutes is normal on a first build)..."
    if [ -n "$NINJA_JOBS" ]; then
        ninja -j "$NINJA_JOBS"
    else
        ninja
    fi
}

# ---------------------------------------------------------------------------
# 4. Build + install RzGhidra against Anvil's bundled Rizin specifically
# ---------------------------------------------------------------------------
build_decompiler() {
    if [ ! -d "$RIZIN_PREFIX" ]; then
        err "Bundled Rizin prefix not found at $RIZIN_PREFIX - build_anvil must"
        err "run first. Skipping decompiler."
        return 1
    fi

    local pkgconfig_dir="${RIZIN_PREFIX}/lib/pkgconfig"
    if [ ! -d "$pkgconfig_dir" ]; then
        err "Expected pkg-config directory not found at $pkgconfig_dir."
        err "Anvil's bundled Rizin layout may have changed - skipping decompiler."
        return 1
    fi

    # NOTE: this function is called as `if build_decompiler; then ...` in main(),
    # which means bash suppresses `set -e` for every command *inside* this
    # function, not just its own return value. So each step below is checked
    # explicitly rather than relying on `set -e` to stop us on failure.

    log "Fetching RzGhidra (decompiler backend) source..."
    rm -rf "$GHIDRA_WORKDIR"
    if ! git clone --depth 1 --recurse-submodules --shallow-submodules \
        https://github.com/rizinorg/rz-ghidra "$GHIDRA_WORKDIR"; then
        err "Failed to clone rz-ghidra. Check your network connection and retry"
        err "with: ./install.sh --decompiler-only"
        return 1
    fi

    log "Building RzGhidra against Anvil's bundled Rizin at:"
    log "  $RIZIN_PREFIX"
    mkdir -p "${GHIDRA_WORKDIR}/build"
    cd "${GHIDRA_WORKDIR}/build"

    if ! PKG_CONFIG_PATH="$pkgconfig_dir" cmake .. -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_PREFIX_PATH="$RIZIN_PREFIX" \
        -DCMAKE_INSTALL_PREFIX="$RIZIN_PREFIX" \
        -DBUILD_CUTTER_PLUGIN=OFF; then
        err "RzGhidra CMake configure step failed. This usually means the"
        err "RzGhidra 'dev' branch has drifted from Anvil's pinned Rizin"
        err "version (v0.9.1). See the error output above for details."
        return 1
    fi

    log "Compiling RzGhidra (bundles Ghidra's Sleigh decompiler core - this"
    log "step also takes real time, expect 10-20+ minutes)..."
    if [ -n "$NINJA_JOBS" ]; then
        if ! ninja -j "$NINJA_JOBS"; then
            err "RzGhidra compilation failed. See the error output above."
            return 1
        fi
    else
        if ! ninja; then
            err "RzGhidra compilation failed. See the error output above."
            return 1
        fi
    fi

    log "Installing RzGhidra into Anvil's bundled Rizin plugin directory..."
    if ! ninja install; then
        err "RzGhidra install step failed. See the error output above."
        return 1
    fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
    if [ "$DECOMPILER_ONLY" -eq 1 ]; then
        log "Building decompiler only (--decompiler-only passed)..."
        if build_decompiler; then
            log "Decompiler installed successfully. Relaunch Anvil to use it:"
            log "  ${BUILD_DIR}/cutter"
        else
            err "Decompiler build failed. See errors above."
            exit 1
        fi
        return
    fi

    log "Building Anvil from: $ANVIL_DIR"

    if [ "$SKIP_DEPS" -eq 0 ]; then
        install_deps
    else
        warn "Skipping dependency installation (--skip-deps passed)."
    fi

    normalize_timestamps
    build_anvil

    if [ "$INSTALL_DECOMPILER" -eq 1 ]; then
        if build_decompiler; then
            log "Decompiler installed successfully."
        else
            warn "Decompiler build was skipped or failed. Anvil will still run,"
            warn "but the Decompiler tab will show 'no decompiler found'."
            warn "You can retry later with: ./install.sh --decompiler-only"
        fi
    fi

    echo
    log "Done! Run Anvil with:"
    log "  ${BUILD_DIR}/cutter"
    echo
}

main "$@"
