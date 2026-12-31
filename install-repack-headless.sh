#!/bin/bash
set -x
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
export XDG_RUNTIME_DIR=/run/user/1000
export GAMEID=gtavi-installer
export WINEPREFIX="$HOME/Games/umu/gtavi-installer"
export PROTONPATH="$HOME/.local/share/Steam/steamapps/common/Proton - Experimental"
export STORE=""
mkdir -p "$HOME/Games/GTAVI/logs"
SETUP="$(find "$HOME/Games/GTAVI/parts" -maxdepth 2 -type f -name setup.exe 2>/dev/null | head -1)"
[ -n "$SETUP" ] || { echo "ERROR: no se encontró setup.exe en ~/Games/GTAVI/parts"; exit 2; }
gamescope --backend headless --xwayland-count 1 -w 1280 -h 800 -- \
  "$HOME/bin/umu-run" "$SETUP" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOICONS /DIR="Z:\home\deck\Games\GTAVI" /LOG="Z:\home\deck\Games\GTAVI\logs\repack-install-inno.log"
rc=$?
echo "INSTALLER_EXIT:$rc"
exit $rc
