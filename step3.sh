#!/usr/bin/env bash
# STEP 3: Pin the current generation for rollback and the validated trial build.
# Safe inside Sway. Your active config is NOT moved or changed here.
# Keep this state directory until you are satisfied with the migration:
#   ${XDG_STATE_HOME:-$HOME/.local/state}/home-manager/sway-migration
# Next: save your work, LOG OUT of Sway, then run ./step4.sh from Ctrl+Alt+F3.

# shellcheck source=./sway-migration-common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/sway-migration-common.sh"
require_user
need nix-store

[[ -f "$migration_state/validated-generation" ]] || die 'Run ./step2.sh first.'
generation=$(cat -- "$migration_state/validated-generation")
valid_generation "$generation"
[[ $(readlink -e "$migration_repo/result") == "$generation" ]] \
  || die 'The build result changed since validation. Run ./step2.sh again.'
previous=$(active_generation) || die 'Cannot locate the currently activated Home Manager generation.'
valid_generation "$previous"
[[ "$previous" != "$generation" ]] || die 'The candidate is already active; do not overwrite the rollback state.'
[[ ! -e "$previous/home-files/.config/sway/config" ]] \
  || die 'The active generation already manages Sway. These scripts are for the first migration.'
exists "$migration_config" || die "No existing Sway config at $migration_config"
! exists "$migration_backup" || die "Backup already exists at $migration_backup; refusing to overwrite it."

umask 077
pin_generation "$previous" "$migration_previous"
pin_generation "$generation" "$migration_candidate"
printf 'Pinned rollback: %s\nPinned trial:    %s\n' "$previous" "$generation"
printf '\nSave your work and log OUT of Sway.\nThen press Ctrl+Alt+F3, log in, and run:\n  cd %q\n  ./step4.sh\n' "$migration_repo"
