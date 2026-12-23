#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

ALL_PACKS=(
  denial_classic_shells
  dux_shell
  gnome_shell
  plasma_shell
  omarchy_shell
  cosmic_shell
  noctalia_shell
)

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] [pack ...]

Install Denial Shell core and optional standalone desktop pack plugins via
denial-plugins. Default installs do NOT modify window frames.

Options:
  --with-core           Remove denial_top_bar (if present) and add plugins/denial_shell
  --all                 Install all 7 desktop packs (excludes denial_shell_window_frames)
  --with-window-frames  Opt in to plugins/denial_shell_window_frames (mutually exclusive with denial_window_frames)
  --apply               Run 'denial-plugins apply' after adding selected plugins
  --list                List available desktop packs and optional extensions
  -h, --help            Show this help message

Desktop packs (--all):
  ${ALL_PACKS[*]}

Optional opt-in extension:
  denial_shell_window_frames

Examples:
  $(basename "$0") --with-core --all --apply
  $(basename "$0") --with-core --apply
  $(basename "$0") dux_shell gnome_shell --apply
  $(basename "$0") --with-core --all --with-window-frames --apply
EOF
}

if [[ $# -eq 0 ]]; then
  usage
  exit 1
fi

APPLY=0
WITH_CORE=0
INSTALL_ALL=0
WITH_WINDOW_FRAMES=0
SELECTED=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --with-core)
      WITH_CORE=1
      shift
      ;;
    --all)
      INSTALL_ALL=1
      shift
      ;;
    --with-window-frames)
      WITH_WINDOW_FRAMES=1
      shift
      ;;
    --apply)
      APPLY=1
      shift
      ;;
    --list)
      printf '%s\n' "${ALL_PACKS[@]}"
      printf '%s\n' "denial_shell_window_frames (opt-in)"
      exit 0
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      SELECTED+=("$1")
      shift
      ;;
  esac
done

if [[ $INSTALL_ALL -eq 1 ]]; then
  if [[ ${#SELECTED[@]} -gt 0 ]]; then
    echo "Cannot combine --all with explicit pack names." >&2
    exit 1
  fi
  SELECTED=("${ALL_PACKS[@]}")
fi

if [[ $WITH_WINDOW_FRAMES -eq 1 ]]; then
  SELECTED+=("denial_shell_window_frames")
fi

if [[ $WITH_CORE -eq 0 && ${#SELECTED[@]} -eq 0 ]]; then
  echo "No plugins specified. Pass --with-core, pack names, --all, or --with-window-frames." >&2
  usage >&2
  exit 1
fi

if ! command -v denial-plugins >/dev/null 2>&1; then
  echo "Error: 'denial-plugins' CLI not found in PATH." >&2
  exit 1
fi

if [[ $WITH_CORE -eq 1 ]]; then
  echo "==> Ensuring built-in denial_top_bar is removed"
  denial-plugins remove denial_top_bar >/dev/null 2>&1 || true
  echo "==> Adding denial_shell (plugins/denial_shell)"
  denial-plugins add "$REPO_ROOT" --path "plugins/denial_shell"
fi

for pack in "${SELECTED[@]}"; do
  pack_path="plugins/${pack}"
  if [[ ! -f "${REPO_ROOT}/${pack_path}/pubspec.yaml" ]]; then
    echo "Error: plugin '${pack}' not found at ${REPO_ROOT}/${pack_path}" >&2
    exit 1
  fi
  echo "==> Adding ${pack} (${pack_path})"
  denial-plugins add "$REPO_ROOT" --path "$pack_path"
done

if [[ $APPLY -eq 1 ]]; then
  echo "==> Applying plugins"
  denial-plugins apply
else
  echo "Done. Run 'denial-plugins apply' to build and activate installed plugins."
fi
