#!/usr/bin/env bash
# STEP 2: Validate the built Sway config and record the exact generation.
# Run inside your existing Sway session. --validate does not reload Sway.
# Next: ./step3.sh

# shellcheck source=./sway-migration-common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/sway-migration-common.sh"
require_user
for command in sway swaymsg swaybar swaylock ghostty rofi; do need "$command"; done

generation=$(readlink -e "$migration_repo/result") \
  || die 'No build result found. Run ./step1.sh first.'
valid_generation "$generation"
generated_config="$generation/home-files/.config/sway/config"
[[ -f "$generated_config" ]] || die 'The build does not include the Sway config.'

for unit in sway-session.target sway-desktop-apps.target swayidle.service \
  sway-polkit-agent.service sway-assign-cgroups.service sway-desktop-autostart.service; do
  [[ -f "$generation/home-files/.config/systemd/user/$unit" ]] \
    || die "The build is missing $unit. Rebuild with the corrected Sway module."
done

if grep -Eq '/usr/libexec/(sway|lxqt-policykit)|/usr/share/sway/config\.d|/etc/sway/config\.d' "$generated_config"; then
  die 'The generated config still references Fedora Sway helpers.'
fi

sway --validate --unsupported-gpu --config "$generated_config"

if exists "$migration_candidate"; then
  [[ $(readlink -e "$migration_candidate") == "$generation" ]] \
    || die 'A different build is already prepared. Refusing to replace the saved trial.'
fi
umask 077
mkdir -p -- "$migration_state"
printf '%s\n' "$generation" > "$migration_state/validated-generation.tmp"
mv -- "$migration_state/validated-generation.tmp" "$migration_state/validated-generation"
printf 'Validation passed for %s\nNext: ./step3.sh\n' "$generation"
