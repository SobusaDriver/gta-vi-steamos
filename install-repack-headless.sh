#!/bin/bash
# Instalador FitGirl headless para SteamOS: gamescope virtual + umu/Proton + cierre
# automático de los diálogos QuickSFV ("Finished") y dxwebsetup que se atascan sin pantalla.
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
  "$HOME/bin/umu-run" "$SETUP" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOICONS /DIR="Z:\home\deck\Games\GTAVI" /LOG="Z:\home\deck\Games\GTAVI\logs\repack-install-inno.log" &
gs_pid=$!

close_stuck_dialogs() {
  if command -v xdotool >/dev/null 2>&1; then
    for sock in /tmp/.X11-unix/X*; do
      [ -S "$sock" ] || continue
      local d=":${sock##*/X}"
      local win
      win=$(DISPLAY="$d" xdotool search --name '^Finished$' 2>/dev/null | head -1 || true)
      if [ -n "${win:-}" ]; then
        echo "Cerrando diálogo atascado (QuickSFV Finished) win=$win en $d"
        DISPLAY="$d" xdotool windowclose "$win" 2>/dev/null || true
      fi
    done
  fi
  # Los redistribuibles de Windows no hacen falta para PengVIn y bloquean el final.
  for p in $(pgrep -u "$USER" -f 'dxwebsetup\.exe|dxwsetup\.exe' 2>/dev/null || true); do
    echo "Matando dxwebsetup atascado pid=$p"
    kill -TERM "$p" 2>/dev/null || true
  done
}

while kill -0 "$gs_pid" 2>/dev/null; do
  close_stuck_dialogs
  sleep 10
done
wait "$gs_pid"
rc=$?
echo "INSTALLER_EXIT:$rc"
exit $rc
