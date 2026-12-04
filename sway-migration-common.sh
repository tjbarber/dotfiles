#!/usr/bin/env bash
# Shared checks for step1.sh through step5.sh and rollback.sh; source this file.
# These shared variables are consumed by the scripts that source this file.
# shellcheck disable=SC2034

set -euo pipefail

migration_repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
migration_state_home=${XDG_STATE_HOME:-"$HOME/.local/state"}
migration_config_home=${XDG_CONFIG_HOME:-"$HOME/.config"}
migration_state="$migration_state_home/home-manager/sway-migration"
migration_config="$migration_config_home/sway"
migration_backup="$migration_config_home/sway.pre-home-manager"
migration_previous="$migration_state/previous-generation"
migration_candidate="$migration_state/candidate-generation"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null || die "Required command not found: $1"; }
exists() { [[ -e "$1" || -L "$1" ]]; }

require_user() {
  ((EUID != 0)) || die 'Run this as your normal user, without sudo.'
  [[ $(uname -s) == Linux ]] || die 'These migration scripts are for Linux.'
}

require_offline() {
  local terminal process_status
  require_user
  need tty
  need pgrep
  terminal=$(tty) || die 'Run this from a local text console after logging out of Sway.'
  case "$terminal" in
    /dev/tty[0-9]*) ;;
    *) die 'Log out of Sway, press Ctrl+Alt+F3, log in, and run this there.' ;;
  esac
  [[ -z ${WAYLAND_DISPLAY:-} && -z ${DISPLAY:-} ]] \
    || die 'This shell still has a graphical display environment. Use a fresh console login.'
  if pgrep -u "$EUID" -x 'sway|\.sway-wrapped' >/dev/null; then
    die 'Sway is still running for your user. Switching consoles alone is not logging out.'
  else
    process_status=$?
    ((process_status == 1)) || die 'Unable to check whether Sway is running.'
  fi
}

valid_generation() {
  [[ "$1" == /nix/store/*-home-manager-generation && -x "$1/activate" ]] \
    || die "Not an available Home Manager generation: $1"
}

active_generation() {
  readlink -e "$migration_state_home/home-manager/gcroots/current-home"
}

pin_generation() {
  local generation=$1 root=$2
  valid_generation "$generation"
  if exists "$root"; then
    [[ $(readlink -e "$root") == "$generation" ]] \
      || die "A different generation is already saved at $root; refusing to overwrite it."
  else
    # Keep this generation alive even if normal old generations are cleaned up.
    nix-store --add-root "$root" --indirect --realise "$generation" >/dev/null
  fi
}

stop_graphical_services() {
  # Only call after require_offline: stopping these targets affects desktop apps.
  systemctl --user stop sway-session.target graphical-session.target
  systemctl --user unset-environment \
    WAYLAND_DISPLAY DISPLAY SWAYSOCK \
    XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE
}
