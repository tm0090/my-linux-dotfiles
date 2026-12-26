#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


is_git_checkout() {
  local dir="$1"
  local top
  [[ -d "$dir" ]] || return 1
  command -v git >/dev/null 2>&1 || return 1
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || return 1
  [[ "$(cd -- "$top" && pwd -P)" == "$(cd -- "$dir" && pwd -P)" ]]
}

log() { printf '\n==> %s\n' "$*"; }

info() { printf '  %s\n' "$*"; }

warn() { printf 'WARNING: %s\n' "$*" >&2; }

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

choose_install_mode() {
  [[ -n "$MODE" ]] || MODE="install"
}

is_arch_linux() {
  local id="" like="" word
  if [[ -r /etc/os-release ]]; then
    id="$(. /etc/os-release >/dev/null 2>&1; printf '%s' "${ID:-}")"
    like="$(. /etc/os-release >/dev/null 2>&1; printf '%s' "${ID_LIKE:-}")"
  fi
  for word in $id $like; do
    case "$word" in
      arch|archlinux|cachyos|manjaro|endeavouros|garuda|artix)
        return 0
        ;;
    esac
  done
  command -v pacman >/dev/null 2>&1
}
