#!/bin/zsh
# Builds Display Toggle.app (ad-hoc signed, with dispctl inside), installs it to
# /Applications, links ~/.local/bin/dispctl to the installed copy and restarts the app.
set -euo pipefail
cd "${0:A:h}"

scripts/bundle.sh -
app="build/Display Toggle.app"
dest="/Applications/Display Toggle.app"

pkill -x DisplayToggle || true
mkdir -p /Applications
if [[ -d "$dest" ]]; then
  # Replace the bundle's contents in place so the registered login item keeps its path.
  rsync -a --delete "$app/" "$dest/"
else
  cp -R "$app" "$dest"
fi

mkdir -p ~/.local/bin
ln -sf "$dest/Contents/MacOS/dispctl" ~/.local/bin/dispctl

rm -rf ~/Applications/"Display Toggle.app"

open "$dest"
echo "installed and started: $dest, ~/.local/bin/dispctl"
