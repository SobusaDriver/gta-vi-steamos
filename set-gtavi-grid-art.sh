#!/bin/bash
# Replace the Steam artwork of the "Grand Theft Auto VI" shortcut (appid 4139931260)
# with a single image. Run when Steam may be open; it stops the game-mode Steam
# service safely (mask + stop), swaps the grid files, then starts it again.
# Usage: bash set-gtavi-grid-art.sh /path/to/image.png [--apply]
# Without --apply it only prepares previews in /tmp/gtavi-grid-new and changes nothing.
set -euo pipefail

APPID=4139931260
GRID="$HOME/.local/share/Steam/userdata/247650321/config/grid"
BACKUP="$HOME/Games/GTAVI/steam-grid-backup"
OUT=/tmp/gtavi-grid-new
SRC="${1:-}"
APPLY=0
[ "${2:-}" = "--apply" ] && APPLY=1

if [ -z "$SRC" ] || [ ! -f "$SRC" ]; then
  echo "Uso: $0 /ruta/imagen.png [--apply]"; exit 2
fi

mkdir -p "$OUT"
# Fit the whole image on each canvas (letterbox/pad, no crop, nothing lost).
ffmpeg -hide_banner -loglevel error -y -i "$SRC" \
  -vf "scale=600:900:force_original_aspect_ratio=decrease,pad=600:900:(ow-iw)/2:(oh-ih)/2:color=black" \
  "$OUT/${APPID}.png"
ffmpeg -hide_banner -loglevel error -y -i "$SRC" \
  -vf "scale=600:900:force_original_aspect_ratio=decrease,pad=600:900:(ow-iw)/2:(oh-ih)/2:color=black" \
  "$OUT/${APPID}p.png"
ffmpeg -hide_banner -loglevel error -y -i "$SRC" \
  -vf "scale=3840:1240:force_original_aspect_ratio=decrease,pad=3840:1240:(ow-iw)/2:(oh-ih)/2:color=black" \
  "$OUT/${APPID}_hero.png"

echo "Previsualizaciones en $OUT:"
ls -la "$OUT"

if [ "$APPLY" -ne 1 ]; then
  echo "Dry-run: no se tocó Steam. Añade --apply para aplicarlo."
  exit 0
fi

BK="$BACKUP/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
cp -a "$GRID/${APPID}.png" "$GRID/${APPID}p.png" "$GRID/${APPID}_hero.png" "$BK/" 2>/dev/null || true
echo "Backup en $BK"

restore_steam() {
  systemctl --user unmask --runtime steam-launcher.service >/dev/null 2>&1 || true
  systemctl --user start steam-launcher.service >/dev/null 2>&1 || true
}
trap restore_steam EXIT

systemctl --user mask --runtime steam-launcher.service >/dev/null
systemctl --user stop steam-launcher.service || true
for _ in $(seq 1 60); do
  if ! pgrep -x steam >/dev/null && ! pgrep -x steamwebhelper >/dev/null; then break; fi
  sleep 1
done
sleep 2
cp -f "$OUT/${APPID}.png" "$GRID/${APPID}.png"
cp -f "$OUT/${APPID}p.png" "$GRID/${APPID}p.png"
cp -f "$OUT/${APPID}_hero.png" "$GRID/${APPID}_hero.png"
restore_steam
trap - EXIT
sleep 12
echo "Aplicado. Steam: $(systemctl --user is-active steam-launcher.service)"
