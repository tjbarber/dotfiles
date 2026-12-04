#!/usr/bin/env bash
# STEP 4: Activate the pinned trial FROM A TEXT CONSOLE, after logging out.
# Do not use sudo. Switching to a console without logging out is insufficient.
# The original config is moved to ~/.config/sway.pre-home-manager (XDG-aware).
# If activation fails, run ./rollback.sh from the same console.
# On success, reboot manually, log into Sway, and run ./step5.sh.

# shellcheck source=./sway-migration-common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/sway-migration-common.sh"
require_offline
need systemctl

generation=$(readlink -e "$migration_candidate") || die 'Run ./step3.sh first.'
previous=$(readlink -e "$migration_previous") || die 'The rollback generation is missing.'
valid_generation "$generation"
valid_generation "$previous"
[[ $(active_generation) == "$previous" ]] \
  || die 'The active generation changed since preparation. Refusing to replace it.'
exists "$migration_config" || die "No original config at $migration_config"
! exists "$migration_backup" || die "Backup already exists: $migration_backup. Use rollback.sh if recovering."

stop_graphical_services
# -T prevents accidentally moving the config inside an existing directory.
mv -T -- "$migration_config" "$migration_backup"

if ! "$generation/activate"; then
  printf '\nActivation failed. Your original config is preserved at:\n  %s\nRun ./rollback.sh from this console before logging into Sway.\n' "$migration_backup" >&2
  exit 1
fi
printf '\nActivation succeeded. Reboot to clear the old unmanaged helpers:\n  sudo systemctl reboot\n\nAfter logging into Sway, run:\n  cd %q\n  ./step5.sh\n' "$migration_repo"
