#!/usr/bin/env bash
# STEP 5: Verify after rebooting and logging into the new Sway session.
# This only checks state and sends one test notification; it starts/stops nothing.
# On failure, inspect the printed journal command or use rollback.sh from a TTY.

# shellcheck source=./sway-migration-common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/sway-migration-common.sh"
require_user
need systemctl
[[ -n ${SWAYSOCK:-} && -n ${WAYLAND_DISPLAY:-} ]] \
  || die 'Run this from a terminal inside your new Sway session.'

generation=$(readlink -e "$migration_candidate") || die 'No prepared trial found.'
[[ $(active_generation) == "$generation" ]] || die 'The prepared trial is not the active generation.'
[[ $(readlink -e "$migration_config/config") == \
   "$(readlink -e "$generation/home-files/.config/sway/config")" ]] \
  || die 'The active Sway config does not match the trial build.'

# The tray wait may take up to 25 seconds after login.
failed=0
for unit in sway-session.target swayidle.service sway-polkit-agent.service \
  sway-assign-cgroups.service sway-desktop-autostart.service \
  sway-desktop-apps.target dunst.service gammastep.service; do
  if systemctl --user is-active --quiet "$unit"; then
    printf 'OK: %s\n' "$unit"
  else
    printf 'NOT ACTIVE: %s\n  Inspect: journalctl --user -b -u %s --no-pager\n' "$unit" "$unit" >&2
    failed=1
  fi
done
if ((failed)); then
  die 'One or more services are not active. If you just logged in, wait 30 seconds and retry.'
fi

if command -v notify-send >/dev/null; then
  notify-send 'Home Manager' 'The new Sway session is running.'
fi
printf '\nConfig and service checks passed. Manually check:\n  - volume and brightness keys\n  - screenshots, launcher, and status bar\n  - notifications and evening screen temperature\n  - screen locking AND unlocking with swaylock\n\nKeep the rollback generation and config backup until these work.\n'
