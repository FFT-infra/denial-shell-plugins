#!/usr/bin/env bash
# Idempotently applies (or checks / reverts) the Denial build-kit runtime
# patches (0.7.6 or 0.7.5) on the current Linux host.
#
# Usage:
#   ./patches/apply_denial_runtime_patches.sh [--check | --revert] [BUILD_KIT_DIR]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATCH_CANDIDATES=(
  "$SCRIPT_DIR/denial-0.7.6-window-frame-corners.patch"
  "$SCRIPT_DIR/denial-0.7.5-window-frame-corners.patch"
)

MODE="apply"
KIT_DIR=""
for arg in "$@"; do
  case "$arg" in
    --check) MODE="check" ;;
    --revert) MODE="revert" ;;
    *) KIT_DIR="$arg" ;;
  esac
done

if [[ -z "$KIT_DIR" ]]; then
  if command -v denial-plugins >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    FLUTTER_BIN="$(denial-plugins prepare 2>/dev/null | jq -er .flutter 2>/dev/null || true)"
    if [[ -n "$FLUTTER_BIN" ]]; then
      KIT_DIR="$(cd "$(dirname "$FLUTTER_BIN")/../.." && pwd)"
    fi
  fi
fi

if [[ -z "$KIT_DIR" ]]; then
  KIT_DIR="$(find "${HOME}/.local/state/denial/plugins/build-kits" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "$KIT_DIR" || ! -d "$KIT_DIR/runtime" ]]; then
  echo "ERROR: Denial build-kit directory not found. Run 'denial-plugins prepare' first or pass BUILD_KIT_DIR." >&2
  exit 1
fi

echo "Target build-kit: $KIT_DIR"
cd "$KIT_DIR"

PATCH_FILE=""
APPLIED=0
for cand in "${PATCH_CANDIDATES[@]}"; do
  [[ -f "$cand" ]] || continue
  if patch -p1 -R --dry-run -s < "$cand" >/dev/null 2>&1; then
    PATCH_FILE="$cand"
    APPLIED=1
    break
  fi
done
if [[ -z "$PATCH_FILE" ]]; then
  for cand in "${PATCH_CANDIDATES[@]}"; do
    [[ -f "$cand" ]] || continue
    if patch -p1 --dry-run -s < "$cand" >/dev/null 2>&1; then
      PATCH_FILE="$cand"
      APPLIED=0
      break
    fi
  done
fi

if [[ -z "$PATCH_FILE" ]]; then
  echo "STATUS: no bundled patch applies cleanly (Denial runtime version may have changed)." >&2
  exit 2
fi

echo "Selected patch: $(basename "$PATCH_FILE")"

case "$MODE" in
  check)
    if [[ "$APPLIED" -eq 1 ]]; then
      echo "STATUS: already applied."
      exit 0
    else
      echo "STATUS: clean and ready to apply."
      exit 0
    fi
    ;;
  revert)
    if [[ "$APPLIED" -eq 1 ]]; then
      patch -p1 -R < "$PATCH_FILE"
      echo "Reverted runtime patch cleanly."
    else
      echo "Patch is not currently applied."
    fi
    ;;
  apply)
    if [[ "$APPLIED" -eq 1 ]]; then
      echo "Runtime patch is already applied."
      exit 0
    fi
    patch -p1 --backup --suffix=.orig < "$PATCH_FILE"
    echo "Applied runtime patch cleanly (originals backed up with .orig)."
    ;;
esac
