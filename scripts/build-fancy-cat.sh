#!/usr/bin/env bash
# Build a fully static (musl) fancy-cat on a desktop with zig, optionally copy it to servers.
# Servers often have an old glibc and too few processes for building mupdf, so build here.
#
#   scripts/build-fancy-cat.sh [--src DIR] [--zig PATH] [--scp HOST]...
#
# The source tree is copied to a temporary build dir; the original checkout is not touched.
set -euo pipefail

SRC_DIR="$HOME/software/fancy-cat"
ZIG="$(command -v zig || true)"
HOSTS=()
while (( $# )); do
    case "$1" in
        --src) SRC_DIR=$2; shift 2 ;;
        --zig) ZIG=$2; shift 2 ;;
        --scp) HOSTS+=("$2"); shift 2 ;;
        -h|--help) sed -n '2,7p' "$0"; exit 0 ;;
        *) echo "unknown argument: $1" >&2; exit 1 ;;
    esac
done
[[ -x "$ZIG" ]] || { echo "zig not found (fancy-cat needs zig 0.15.2); pass --zig" >&2; exit 1; }
[[ -f "$SRC_DIR/build.zig" ]] || { echo "not a fancy-cat checkout: $SRC_DIR" >&2; exit 1; }
[[ -f "$SRC_DIR/deps/mupdf/Makefile" ]] || { echo "run: git -C $SRC_DIR submodule update --init --recursive" >&2; exit 1; }

BUILD="${TMPDIR:-/tmp}/fancy-cat-musl-build"
mkdir -p "$BUILD"
rsync -a --delete --exclude deps/mupdf/build --exclude deps/mupdf/local \
      --exclude .zig-cache --exclude zig-out "$SRC_DIR/" "$BUILD/"
cd "$BUILD"

TARGET=x86_64-linux-musl
# Build vendored mupdf with zig's musl toolchain first; the zig build step then finds it up to date.
make -j"$(nproc)" -C deps/mupdf HAVE_X11=no HAVE_GLUT=no HAVE_LIBCRYPTO=no \
    CC="$ZIG cc -target $TARGET" CXX="$ZIG c++ -target $TARGET" AR="$ZIG ar" \
    "XCFLAGS=-w -DTOFU -DTOFU_CJK -DFZ_ENABLE_PDF=1 -DFZ_ENABLE_XPS=0 -DFZ_ENABLE_SVG=0 -DFZ_ENABLE_CBZ=0 -DFZ_ENABLE_IMG=0 -DFZ_ENABLE_HTML=0 -DFZ_ENABLE_EPUB=0" \
    tools=no apps=no prefix=./local install
"$ZIG" build -Dtarget="$TARGET" --release=small

OUT="$BUILD/zig-out/bin/fancy-cat"
file "$OUT" | grep -q "statically linked" || { echo "result is not static: $(file "$OUT")" >&2; exit 1; }
echo "built: $OUT ($("$OUT" --version))"

for h in "${HOSTS[@]}"; do
    ssh "$h" 'mkdir -p ~/.local/bin'
    scp -q "$OUT" "$h:.local/bin/fancy-cat"
    echo "copied to $h:~/.local/bin/fancy-cat"
done
