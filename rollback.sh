#!/usr/bin/env bash
# ROLLBACK: Restore the Home Manager generation and Sway config from before
# this trial. This does NOT edit or revert your repository, Git index, or Nix
# source files. It never deletes the saved generations or your config backup.
#
# WHEN TO USE:
#   - step4.sh failed after moving your original config; or
#   - the new Sway session starts incorrectly or its services do not work.
#
# HOW TO RUN:
#   1. Save work and log OUT of Sway (do not merely switch consoles).
#   2. Press Ctrl+Alt+F3 and log in as your normal user.
#   3. cd ~/Projects/dotfiles
#   4. ./rollback.sh              # No sudo.
#   5. If it succeeds: sudo systemctl reboot
#
# If Sway cannot start, use the text console directly. If it is still running
# but unusable, log out that graphical session before running this script.
# Do not use loginctl terminate-user: that would also kill your console.
#
# SAVED STATE (respects XDG_STATE_HOME and XDG_CONFIG_HOME):
#   ~/.local/state/home-manager/sway-migration/previous-generation
#       A Nix GC root pointing to the old generation, created by step3.sh.
#   ~/.local/state/home-manager/sway-migration/candidate-generation
#       The pinned trial generation.
#   ~/.config/sway.pre-home-manager
#       Your original Sway directory or symlink, moved by step4.sh.
#
# Recovery order: stop graphical services, activate the old generation,
# preserve any leftover trial config under the migration state directory,
# then restore the original Sway config. If any action fails, stop and inspect
# its error; do not delete the backup to make the script continue.
#
# AFTER ROLLBACK:
# The repository still imports sway.nix. Fix it, or remove that import before
# a later normal build/activation, otherwise you will apply the trial again.
# These scripts intentionally do not overwrite an existing trial/backup.

# shellcheck source=./sway-migration-common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/sway-migration-common.sh"
require_offline
need systemctl

previous=$(readlink -e "$migration_previous") || die 'No rollback generation found. Was step3.sh completed?'
valid_generation "$previous"
exists "$migration_backup" \
  || die 'No original-config backup found. Activation may not have started, or rollback already completed.'

stop_graphical_services
if ! "$previous/activate"; then
  die "Old-generation activation failed. Your original config remains at $migration_backup."
fi

# Preserve even unexpected user-created files instead of deleting them.
if exists "$migration_config"; then
  recovery_dir=$(mktemp -d "$migration_state/after-trial.XXXXXX")
  mv -T -- "$migration_config" "$recovery_dir/sway"
  printf 'Preserved leftover trial config at %s/sway\n' "$recovery_dir"
fi
mv -T -- "$migration_backup" "$migration_config"
printf '\nRollback complete. Reboot before starting Sway again:\n  sudo systemctl reboot\n\nYour Nix source files were not reverted. Review the sway.nix import before your next activation.\n'
