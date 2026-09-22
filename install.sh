#!/bin/bash
# Install and enable the aur-bump user timer.

set -e

UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

install -Dm644 -t "$UNITDIR" systemd/aur-bump.service systemd/aur-bump.timer

systemctl --user daemon-reload
systemctl --user enable --now aur-bump.timer
systemctl --user list-timers aur-bump.timer --no-pager
