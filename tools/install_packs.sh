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

Install optional standalone Denial desktop pack plugins via denial-plugins.

Options:
  --all          Install all optional desktop packs under plugins/
  --apply        Run 'denial-plugins apply' after adding selected packs
  --list         List available optional desktop packs and exit
  -h, --help     Show this help message

Available packs:
  ${ALL_PACKS[*]}

Examples:
  $(basename "$0") denial_classic_shells
  $(basename "$0") dux_shell --apply
  $(basename "$0") --all --apply
EOF
}

if [[ $# -eq 0 ]]; then
  usage
  exit 1
fi

APPLY=0
INSTALL_ALL=0
SELECTED=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --all)
      INSTALL_ALL=1
      shift
      ;;
    --apply)
      APPLY=1
      shift
      ;;
    --list)
      printf '%s\n' "${ALL_PACKS[@]}"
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

if [[ ${#SELECTED[@]} -eq 0 ]]; then
  echo "No packs specified. Pass pack names or --all." >&2
  usage >&2
  exit 1
fi

if ! command -v denial-plugins >/dev/null 2>&1; then
  echo "Error: 'denial-plugins' CLI not found in PATH." >&2
  exit 1
fi

for pack in "${SELECTED[@]}"; do
  pack_path="plugins/${pack}"
  if [[ ! -f "${REPO_ROOT}/${pack_path}/pubspec.yaml" ]]; then
    echo "Error: pack '${pack}' not found at ${REPO_ROOT}/${pack_path}" >&2
    exit 1
  fi
  echo "==> Adding ${pack} (${pack_path})"
  denial-plugins add "$REPO_ROOT" --path "$pack_path"
done

if [[ $APPLY -eq 1 ]]; then
  echo "==> Applying plugins"
  denial-plugins apply
else
  echo "Done. Run 'denial-plugins apply' to build and activate installed packs."
fi
