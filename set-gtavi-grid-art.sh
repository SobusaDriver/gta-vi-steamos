#!/bin/bash
# Replace the Steam artwork of the "Grand Theft Auto VI" shortcut (appid 4139931260)
# with one image, using the right aspect per Steam slot:
#   <appid>.png        wide capsule   920x430  (full image centred over a blurred copy)
#   <appid>p.png       portrait cover 1200x1800 (2:3 crop, sides cut)
#   <appid>_hero.png   hero banner    3840x1240 (full image centred over a blurred copy)
# Usage: bash set-gtavi-grid-art.sh /path/to/image.png [--apply]
# Without --apply it only prepares previews in /tmp/gtavi-grid-new and changes nothing.
set -euo pipefail

APPID=4139931260
CFG=""
for d in "$HOME"/.local/share/Steam/userdata/*/config; do
  [ -f "$d/shortcuts.vdf" ] && CFG="$d" && break
done
GRID="${CFG:-$HOME/.local/share/Steam/userdata/247650321/config}/grid"
BACKUP="$HOME/Games/GTAVI/steam-grid-backup"
OUT=/tmp/gtavi-grid-new
SRC="${1:-}"
APPLY=0
[ "${2:-}" = "--apply" ] && APPLY=1

if [ -z "$SRC" ] || [ ! -f "$SRC" ]; then
  echo "Uso: $0 /ruta/imagen.png [--apply]"; exit 2
fi
command -v ffmpeg >/dev/null || { echo 'Falta ffmpeg'; exit 3; }

mkdir -p "$OUT"

# Wide capsule 920x430: full image fitted inside, blurred copy behind (no crop, no bars).
ffmpeg -hide_banner -loglevel error -y -i "$SRC" -filter_complex \
  "[0:v]split=2[bg][fg];[bg]scale=920:430:force_original_aspect_ratio=increase,crop=920:430,boxblur=25:2,eq=brightness=-0.12[bgb];[fg]scale=920:430:force_original_aspect_ratio=decrease[fgs];[bgb][fgs]overlay=(W-w)/2:(H-h)/2" \
  -frames:v 1 "$OUT/${APPID}.png"

# Portrait cover 1200x1800: 2:3 centre crop (sides cut, full height kept).
ffmpeg -hide_banner -loglevel error -y -i "$SRC" \
  -vf "scale=1200:1800:force_original_aspect_ratio=increase,crop=1200:1800" \
  -frames:v 1 "$OUT/${APPID}p.png"

# Hero 3840x1240: full image fitted inside, blurred copy behind.
ffmpeg -hide_banner -loglevel error -y -i "$SRC" -filter_complex \
  "[0:v]split=2[bg][fg];[bg]scale=3840:1240:force_original_aspect_ratio=increase,crop=3840:1240,boxblur=60:3,eq=brightness=-0.12[bgb];[fg]scale=3840:1240:force_original_aspect_ratio=decrease[fgs];[bgb][fgs]overlay=(W-w)/2:(H-h)/2" \
  -frames:v 1 "$OUT/${APPID}_hero.png"

echo "Previsualizaciones en $OUT:"
ls -la "$OUT"

if [ "$APPLY" -ne 1 ]; then
  echo "Dry-run: no se tocó Steam. Añade --apply para aplicarlo."
  exit 0
fi

BK="$BACKUP/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK" "$GRID"
cp -a "$GRID/${APPID}.png" "$GRID/${APPID}p.png" "$GRID/${APPID}_hero.png" "$BK/" 2>/dev/null || true
echo "Backup en $BK"

restore_steam() {
  systemctl --user unmask --runtime steam-launcher.service >/dev/null 2>&1 || true
  systemctl --user start steam-launcher.service >/dev/null 2>&1 || true
}
trap restore_steam EXIT

if systemctl --user is-active --quiet steam-launcher.service 2>/dev/null; then
  systemctl --user mask --runtime steam-launcher.service >/dev/null 2>&1 || true
  systemctl --user stop steam-launcher.service || true
  for _ in $(seq 1 60); do
    pgrep -x steam >/dev/null 2>&1 || pgrep -x steamwebhelper >/dev/null 2>&1 || break
    sleep 1
  done
  sleep 2
fi
cp -f "$OUT/${APPID}.png" "$GRID/${APPID}.png"
cp -f "$OUT/${APPID}p.png" "$GRID/${APPID}p.png"
cp -f "$OUT/${APPID}_hero.png" "$GRID/${APPID}_hero.png"
chmod 644 "$GRID/${APPID}.png" "$GRID/${APPID}p.png" "$GRID/${APPID}_hero.png"
restore_steam
trap - EXIT
sleep 2
echo "Aplicado. Steam: $(systemctl --user is-active steam-launcher.service 2>/dev/null || true)"
