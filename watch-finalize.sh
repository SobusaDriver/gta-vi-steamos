#!/bin/bash
set -uo pipefail
LOG="$HOME/Games/GTAVI/logs/finalize.log"
mkdir -p "$(dirname "$LOG")"
{
echo "WATCH START $(date -Is)"
while systemctl --user is-active --quiet gtavi-repack-install; do
  echo "installing... $(date +%T) game=$(du -sh "$HOME/Games/GTAVI/game" 2>/dev/null | cut -f1)"
  sleep 300
done
sleep 15
echo "INSTALLER UNIT DONE $(date -Is)"
if tr -d '\r' < "$HOME/Games/GTAVI/logs/repack-install.log" 2>/dev/null | tail -40 | grep -q 'INSTALLER_EXIT:0'; then
  echo 'INSTALLER_EXIT:0 OK'
else
  echo 'WARN: no INSTALLER_EXIT:0; NO borro el repack'
  exit 0
fi
EXE="$HOME/Games/GTAVI/game/game_scarlett_master.exe"
if [ ! -f "$EXE" ]; then echo "ERROR: falta $EXE; NO borro el repack"; exit 1; fi
SIZE=$(du -sb "$HOME/Games/GTAVI/game" | awk '{print $1}')
echo "game size bytes: $SIZE"
if [ "$SIZE" -lt 204010000000 ]; then
  echo "WARN: game/ < 190 GiB; posible instalación incompleta; NO borro el repack"
  exit 2
fi
bash "$HOME/Games/GTAVI/scripts/gta-vi-steamos-setup.sh" --stage finish --clean-repack
echo "FINALIZE_EXIT:$?"
} >> "$LOG" 2>&1
