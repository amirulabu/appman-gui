#!/usr/bin/env bash
set -euo pipefail
# Package the upstream shell sources alongside their license, outside PATH.
rev=fcfbe35ae9878b0a0dd16ebea940ad9e88e1db0f
cache="build/appman-source/$rev"
dest="$1/lib/appman-gui"
mkdir -p "$cache/modules" "$dest/modules"
for file in APP-MANAGER LICENSE modules/{database,install,management,template}.am; do
  if [[ ! -s "$cache/$file" ]]; then
    curl --retry 3 -fsSL "https://raw.githubusercontent.com/ivan-hc/AM/$rev/$file" -o "$cache/$file.tmp"
    mv "$cache/$file.tmp" "$cache/$file"
  fi
done
cp "$cache/LICENSE" "$dest/"
cp "$cache"/modules/*.am "$dest/modules/"
# AppMan normally fetches missing modules into the user's writable install.
# Use our matching copies without modifying any existing installation.
# Skip shell completions and desktop URL registration for this private CLI.
sed -e '1173,1203d' -e '1223,1231d' -e '1a\
# Modified by AppMan GUI 2026-12-29. Use bundled modules and noninteractive setup. Skip shell and URL registration.\
export appman_location="${appman_location:-$HOME/Applications}"\
export PATH="${0%/*}:${XDG_BIN_HOME:-$HOME/.local/bin}:$PATH"
' -e '/^_use_module() {/a\
    MODULES_PATH="${CLI_PATH%/*}/modules"
' "$cache/APP-MANAGER" > "$dest/appman"
chmod 755 "$dest/appman"
printf 'AppMan from https://github.com/ivan-hc/AM/tree/%s\nGNU GPL v3. See LICENSE and the bundled shell sources.\n' "$rev" > "$dest/NOTICE"
