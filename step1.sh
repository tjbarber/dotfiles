#!/usr/bin/env bash
# STEP 1: Build. Safe to run inside your existing Sway session.
# This does not activate anything, stage files, or change your Git index.
# Next: ./step2.sh

# shellcheck source=./sway-migration-common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/sway-migration-common.sh"
require_user
need nix
need git
cd -- "$migration_repo"

git ls-files --error-unmatch nix/sway.nix >/dev/null 2>&1 \
  || die 'Stage the new module first with: git add nix/sway.nix'

nix --extra-experimental-features 'nix-command flakes' \
  build .#homeConfigurations.tjbarber.activationPackage

[[ -f result/home-files/.config/sway/config ]] \
  || die 'The build does not contain Sway. Check that home.nix imports ./sway.nix.'
printf 'Build succeeded. Nothing activated. Next: ./step2.sh\n'
