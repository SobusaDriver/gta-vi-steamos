#!/usr/bin/env bash
# progress.sh — progreso de la instalación del repack GTA VI en la Deck.
# Uso:
#   bash progress.sh            # una foto
#   bash progress.sh --watch    # refresca cada 15 s (o: --watch 30)
# El instalador va en modo silencioso (sin ventana); esto se basa en el tamaño de game/.
set -uo pipefail

EXPECTED_GIB=208.8
GAME="$HOME/Games/GTAVI/game"
BASE="$HOME/Games/GTAVI"
INSTALL_UNIT="gtavi-repack-install"
WATCH_UNIT="gtavi-finalize-watch"

interval=15
watch=0
while [ $# -gt 0 ]; do
  case "$1" in
    --once) watch=0; shift ;;
    --watch) watch=1; shift; if [ $# -gt 0 ] && [[ "$1" =~ ^[0-9]+$ ]]; then interval=$1; shift; fi ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; exit 2 ;;
  esac
done

fmt_eta() {
  local s=$1
  if [ "$s" -lt 0 ] || [ "$s" -gt 31536000 ]; then echo "--"; return; fi
  printf '%dh %02dm' $((s/3600)) $(((s%3600)/60))
}

snapshot() {
  local bytes pct active watch_state free top_proc line speed="--" eta="--" prev_file prev_ts
  prev_file=$(mktemp)
  prev_ts=$(date +%s)
  bytes=$(du -sb "$GAME" 2>/dev/null | awk '{print $1}')
  [ -n "$bytes" ] || bytes=0
  if [ "$watch" -eq 1 ]; then
    # segunda muestra en un poll corto para velocidad/ETA
    sleep 3
    local bytes2 ts2 delta
    bytes2=$(du -sb "$GAME" 2>/dev/null | awk '{print $1}'); [ -n "$bytes2" ] || bytes2=0
    ts2=$(date +%s)
    delta=$((bytes2 - bytes))
    if [ "$delta" -gt 0 ]; then
      bytes=$bytes2
      local mbps=$((delta / (ts2 - prev_ts) / 1024))
      speed="${mbps} KiB/s ($(awk -v v="$mbps" 'BEGIN{printf "%.1f", v/1024}') MB/s)"
      local total expected remaining secs
      expected=$(awk -v g="$EXPECTED_GIB" 'BEGIN{printf "%.0f", g*1024*1024*1024}')
      remaining=$((expected - bytes)); [ "$remaining" -gt 0 ] || remaining=0
      if [ "$mbps" -gt 0 ]; then secs=$((remaining / (mbps*1024))); eta=$(fmt_eta "$secs"); fi
    fi
  fi
  rm -f "$prev_file"
  pct=$(awk -v b="$bytes" -v g="$EXPECTED_GIB" 'BEGIN{printf "%.1f", b*100/(g*1024*1024*1024)}')
  active=$(systemctl --user is-active "$INSTALL_UNIT" 2>/dev/null || true)
  watch_state=$(systemctl --user is-active "$WATCH_UNIT" 2>/dev/null || true)
  free=$(df -BG --output=avail /home 2>/dev/null | tail -1 | tr -dc '0-9')
  top_proc=$(ps -eo pcpu,comm --sort=-pcpu 2>/dev/null | awk 'NR==2{printf "%s%% %s", $1, $2}')
  line=$(tail -1 "$BASE/logs/finalize.log" 2>/dev/null || true)
  printf '[%s] game/: %.2f GiB / %.1f GiB (%s%%) | vel: %s | ETA: %s | instalar: %s | watcher: %s | libre: %sG | top: %s\n' \
    "$(date '+%Y-%m-%d %H:%M:%S')" "$(awk -v b="$bytes" 'BEGIN{print b/1073741824}')" "$EXPECTED_GIB" "$pct" \
    "$speed" "$eta" "$active" "$watch_state" "$free" "$top_proc"
  printf '   último watcher: %s\n' "$line"
  if [ -f "$GAME/game_scarlett_master.exe" ]; then
    printf '   ✅ game/game_scarlett_master.exe existe\n'
  fi
}

if [ "$watch" -eq 0 ]; then
  snapshot
else
  while :; do
    snapshot
    sleep "$interval"
  done
fi
