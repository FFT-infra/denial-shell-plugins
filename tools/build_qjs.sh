#!/bin/sh
# Builds libdenial_qjs.so (QuickJS-ng C ABI bridge) locally for the current
# host architecture (x86_64 or aarch64) and installs it next to denial_shell_kit.json
# without committing binary .so artifacts to git.
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
NATIVE_DIR="$REPO_ROOT/native/denial_qjs"

QJS_TAG="${DENIAL_QJS_TAG:-v0.18.0}"
QJS_SRC="${QUICKJS_NG_SRC:-${XDG_CACHE_HOME:-$HOME/.cache}/denial-qjs-src-$QJS_TAG}"
BUILD_DIR="${DENIAL_QJS_BUILD_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/denial-qjs-build-$(uname -m)}"
INSTALL_DIR="${DENIAL_QJS_INSTALL_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/denial/plugins/libs}"

if [ ! -f "$QJS_SRC/quickjs.h" ]; then
  echo "== Fetching quickjs-ng ($QJS_TAG) into $QJS_SRC"
  mkdir -p "$(dirname "$QJS_SRC")"
  rm -rf "$QJS_SRC"
  git clone --depth 1 --branch "$QJS_TAG" https://github.com/quickjs-ng/quickjs.git "$QJS_SRC"
fi

echo "== Configuring libdenial_qjs.so for $(uname -m)"
cmake -S "$NATIVE_DIR" -B "$BUILD_DIR" \
  -DCMAKE_BUILD_TYPE=Release \
  -DQUICKJS_NG_SRC="$QJS_SRC"

echo "== Building libdenial_qjs.so"
JOBS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
cmake --build "$BUILD_DIR" --target denial_qjs -j "$JOBS"

SO_PATH="$BUILD_DIR/libdenial_qjs.so"
if [ ! -f "$SO_PATH" ]; then
  echo "ERROR: Expected $SO_PATH after build" >&2
  exit 1
fi

mkdir -p "$INSTALL_DIR"
TMP_DST="$INSTALL_DIR/libdenial_qjs.so.tmp.$$"
cp "$SO_PATH" "$TMP_DST"
command -v strip >/dev/null 2>&1 && strip --strip-unneeded "$TMP_DST" || true
chmod 755 "$TMP_DST"
mv "$TMP_DST" "$INSTALL_DIR/libdenial_qjs.so"

echo "== Installed $INSTALL_DIR/libdenial_qjs.so"
ls -lh "$INSTALL_DIR/libdenial_qjs.so"
command -v file >/dev/null 2>&1 && file "$INSTALL_DIR/libdenial_qjs.so" || true
command -v ldd >/dev/null 2>&1 && ldd "$INSTALL_DIR/libdenial_qjs.so" || true
