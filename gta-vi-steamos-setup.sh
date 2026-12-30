#!/usr/bin/env bash
# gta-vi-steamos-setup.sh
# Automatiza la preparación de GTA VI (Xbox Series Recompile) en SteamOS con PengVIn nativo.
#
# Ejecutar EN LA STEAM DECK como usuario "deck" (sin sudo):
#   bash gta-vi-steamos-setup.sh [opciones]
#
# Opciones:
#   --stage <prep|torrent|pengvin|optimize|finish|all>   Fase a ejecutar (por defecto: all)
#   --wait-download        Espera a que Transmission termine la descarga (100 %)
#   --clean-repack         En finish: borra parts/ sin preguntar (destructivo)
#   --keep-boxes           No borra los contenedores Distrobox al terminar el build
#   --force                Continúa aunque falte espacio o falle una comprobación
#   --force-build          Ignora el bundle prebuilt del release y compila localmente
#   --min-free-gb <N>      Espacio libre mínimo antes de descargar (por defecto 360)
#   -h, --help
#
# Orden de --stage all:
#   1. prep      Auditoría, carpetas, backup de shortcuts.vdf, chequeo de espacio
#   2. torrent   Flatpak Transmission (daemon + systemd --user), settings, magnet, peers
#   3. pengvin   Clona fuente firmada por hash, compila en Ubuntu 24.04 (glibc 2.39),
#                verifica en host, instala en ~/.local/share/PengVIn y borra el contenedor
#   4. optimize  Escribe ~/.config/PengVIn/config.toml para RDNA2/Steam Deck y baja FSR 4
#   5. finish    Requiere ~/Games/GTAVI/game/game_scarlett_master.exe; borra el repack
#
# Requisitos: SteamOS con distrobox+podman+flatpak+git (ya vienen de fábrica).
# Legal: úsalo solo con una copia de GTA VI que poseas legalmente.

set -euo pipefail

# ---------------------------------------------------------------------------
# Configuración
# ---------------------------------------------------------------------------
MAGNET='magnet:?xt=urn:btih:00D4FB6A08723291E813E590AF693EA10214E3ED&dn=Grand+Theft+Auto+VI+%28v1.0.2.1+Xbox+Series+Recompile+%2B+Americas+Launcher%2C+MULTi13%29+%5BFitGirl+Repack%5D&tr=udp%3A%2F%2Fopentor.net%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.opentrackr.org%3A1337%2Fannounce&tr=udp%3A%2F%2Ftracker.torrent.eu.org%3A451%2Fannounce&tr=udp%3A%2F%2Ftracker.qu.ax%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.fnix.net%3A6969%2Fannounce&tr=udp%3A%2F%2Fevan.im%3A6969%2Fannounce&tr=udp%3A%2F%2Fmartin-gebhardt.eu%3A25%2Fannounce&tr=https%3A%2F%2Fshahidrazi.online%3A443%2Fannounce&tr=http%3A%2F%2Fwegkxfcivgx.ydns.eu%3A80%2Fannounce&tr=http%3A%2F%2Flucke.fenesisu.moe%3A6969%2Fannounce&tr=udp%3A%2F%2Fextracker.dahrkael.net%3A6969%2Fannounce&tr=https%3A%2F%2Ftracker.alaskantf.com%3A443%2Fannounce&tr=https%3A%2F%2Ftracker.qingwa.pro%3A443%2Fannounce&tr=udp%3A%2F%2Ftracker.playground.ru%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.opentrackr.org%3A1337%2Fannounce&tr=http%3A%2F%2Ftracker.openbittorrent.com%3A80%2Fannounce&tr=udp%3A%2F%2Fopentracker.i2p.rocks%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.internetwarriors.net%3A1337%2Fannounce&tr=udp%3A%2F%2Ftracker.leechers-paradise.org%3A6969%2Fannounce&tr=udp%3A%2F%2Fcoppersurfer.tk%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.zer0day.to%3A1337%2Fannounce'

PENGVIN_REPO='https://oak.radicle.garden/rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b.git'
PENGVIN_COMMIT='868b0c824a88fde6517187d9b02a0397a2e3ffbc'
PENGVIN_RID='rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b'
PENGVIN_BOX='pengvin-u24'
PENGVIN_IMAGE='docker.io/library/ubuntu:24.04'
PENGVIN_OLD_BOX='pengvin'
GH_REPO='SobusaDriver/gta-vi-steamos'
GH_TAG='pengvin-0.3.3-868b0c824a88'
PENGVIN_ASSET='pengvin-0.3.3-868b0c824a88-linux-x86_64-glibc2.39'
PENGVIN_SHA256='d5bd76fd75ee943f96dfc279726cd7caacb527da93c9f1228f7e46c10ca496fc'

TR_APP='com.transmissionbt.Transmission'
TR_CONFIG_DIR="$HOME/.config/transmission-daemon"

BASE="$HOME/Games/GTAVI"
PARTS_DIR="$BASE/parts"
GAME_DIR="$BASE/game"
SRC_DIR="$BASE/PengVIn"
SCRIPTS_DIR="$BASE/scripts"
LOGS_DIR="$BASE/logs"
PV_DATA="$HOME/.local/share/PengVIn"
PV_BIN="$PV_DATA/current/pengvin"
PV_BUILD_BASE="$HOME/.local/share/pv-u24"
PV_TARGET="$PV_BUILD_BASE/target"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/PengVIn"
CONFIG_FILE="$CONFIG_DIR/config.toml"

STAGE='all'
WAIT_DOWNLOAD=0
CLEAN_REPACK=0
KEEP_BOXES=0
FORCE=0
FORCE_BUILD=0
MIN_FREE_GB=360

# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------
log() { printf '\n==> %s\n' "$*"; }
warn() { printf 'AVISO: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() { sed -n '2,30p' "$0"; exit 0; }

tr_remote() {
  flatpak run --command=transmission-remote "$TR_APP" 127.0.0.1:9091 "$@"
}

free_gb() {
  df -BG --output=avail /home 2>/dev/null | tail -1 | tr -dc '0-9'
}

box_exists() {
  distrobox list --no-color 2>/dev/null | grep -qE "\|[[:space:]]*$1[[:space:]]*\|"
}

magnet_hash() {
  printf '%s' "$MAGNET" | sed -nE 's/.*btih:([0-9a-fA-F]+).*/\1/p' | tr 'A-F' 'a-f'
}

# ---------------------------------------------------------------------------
# Fase 0: preparación
# ---------------------------------------------------------------------------
stage_prep() {
  log 'Fase 0: preparación'
  [ "$(id -u)" -ne 0 ] || die 'No ejecutar como root; usa el usuario deck.'
  if ! grep -q '^ID=steamos' /etc/os-release 2>/dev/null; then
    warn 'Esto no parece SteamOS; el script está pensado para SteamOS + RDNA2/3/4.'
  fi
  grep -q avx2 /proc/cpuinfo || warn 'CPU sin AVX2: PengVIn no funcionará.'
  if command -v vulkaninfo >/dev/null 2>&1; then
    vulkaninfo --summary 2>/dev/null | grep -q 'RADV' || warn 'No se detectó RADV; PengVIn espera un AMD Radeon RDNA 2/3/4.'
  fi

  mkdir -p "$PARTS_DIR" "$LOGS_DIR" "$SCRIPTS_DIR"
  if [ ! -f "$BASE/shortcuts.vdf.bak" ]; then
    cp -n "$HOME"/.local/share/Steam/userdata/*/config/shortcuts.vdf "$BASE/shortcuts.vdf.bak" 2>/dev/null || true
  fi

  local free
  free=$(free_gb)
  log "Espacio libre: ${free} GB (pico de instalación estimado: ~356 GB = 147,4 GiB repack + 208,8 GiB juego)"
  local parts_bytes=0
  if [ -d "$PARTS_DIR" ]; then
    parts_bytes=$(du -sb "$PARTS_DIR" 2>/dev/null | awk '{print $1}')
  fi
  if [ "${parts_bytes:-0}" -lt 1000000000 ] && [ "$free" -lt "$MIN_FREE_GB" ] && [ "$FORCE" -ne 1 ]; then
    die "Espacio insuficiente (${free} GB < ${MIN_FREE_GB} GB). Desinstala juegos de Steam/Heroic y repite, o pasa --force."
  fi
  log 'Preparación OK'
}

# ---------------------------------------------------------------------------
# Fase 1: Transmission + magnet
# ---------------------------------------------------------------------------
stage_torrent() {
  log 'Fase 1: Transmission (Flatpak) + descarga'
  if ! flatpak list --user --app 2>/dev/null | grep -q "$TR_APP"; then
    flatpak install --user -y flathub "$TR_APP"
  fi

  mkdir -p "$TR_CONFIG_DIR" "$PARTS_DIR"
  if [ ! -f "$TR_CONFIG_DIR/settings.json" ]; then
    flatpak run --command=transmission-daemon "$TR_APP" \
      --config-dir "$TR_CONFIG_DIR" --dump-settings > "$TR_CONFIG_DIR/settings.json"
  fi

  python3 - "$TR_CONFIG_DIR/settings.json" "$PARTS_DIR" <<'PY'
import json, sys
path, parts = sys.argv[1], sys.argv[2]
with open(path) as f:
    d = json.load(f)
d.update({
    "download_dir": parts,
    "incomplete_dir_enabled": False,
    "rpc_enabled": True,
    "rpc_port": 9091,
    "rpc_bind_address": "127.0.0.1",
    "rpc_authentication_required": False,
    "rpc_host_whitelist_enabled": False,
    "rpc_whitelist_enabled": True,
    "rpc_whitelist": "127.0.0.1,::1",
    "lpd_enabled": False,
    "dht_enabled": True,
    "pex_enabled": True,
    "start_added_torrents": True,
    "cache_size_mib": 256,
    "peer_limit_global": 500,
    "peer_limit_per_torrent": 200,
})
with open(path, "w") as f:
    json.dump(d, f, indent=2)
PY

  mkdir -p "$HOME/.config/systemd/user"
  cat > "$HOME/.config/systemd/user/transmission-daemon.service" <<EOF
[Unit]
Description=Transmission daemon (Flatpak)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/bin/flatpak run --command=transmission-daemon $TR_APP --foreground --config-dir $TR_CONFIG_DIR --download-dir $PARTS_DIR
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
  systemctl --user daemon-reload
  systemctl --user enable transmission-daemon.service >/dev/null 2>&1 || true
  if ! systemctl --user is-active --quiet transmission-daemon.service; then
    systemctl --user start transmission-daemon.service
  fi

  local i
  for i in $(seq 1 30); do
    tr_remote -si >/dev/null 2>&1 && break
    sleep 1
  done
  tr_remote -si >/dev/null 2>&1 || die 'El RPC de Transmission no responde en 127.0.0.1:9091.'

  # Límites de peers (global 500 / por torrent 200)
  python3 - <<'PY' || true
import json, urllib.request, urllib.error
base = "http://127.0.0.1:9091/transmission/rpc"
sid = None
def rpc(method, **kw):
    global sid
    body = json.dumps({"method": method, "arguments": kw}).encode()
    for _ in range(2):
        req = urllib.request.Request(base, data=body, headers={"Content-Type": "application/json"})
        if sid:
            req.add_header("X-Transmission-Session-Id", sid)
        try:
            return json.load(urllib.request.urlopen(req, timeout=10))
        except urllib.error.HTTPError as e:
            if e.code == 409:
                sid = e.headers.get("X-Transmission-Session-Id")
                continue
            raise
rpc("session-set", **{"peer-limit-global": 500})
t = rpc("torrent-get", fields=["id"])
for row in t["arguments"]["torrents"]:
    rpc("torrent-set", ids=[row["id"]], **{"peer-limit": 200})
PY

  local hash
  hash=$(magnet_hash)
  if [ -n "$hash" ] && tr_remote -t all -i 2>/dev/null | grep -qi "Hash: $hash"; then
    log 'El torrent ya está añadido; no lo duplico.'
  else
    tr_remote -a "$MAGNET" >/dev/null || die 'No se pudo añadir el magnet.'
    sleep 2
    python3 - <<'PY' || true
import json, urllib.request, urllib.error
base = "http://127.0.0.1:9091/transmission/rpc"
sid = None
def rpc(method, **kw):
    global sid
    body = json.dumps({"method": method, "arguments": kw}).encode()
    for _ in range(2):
        req = urllib.request.Request(base, data=body, headers={"Content-Type": "application/json"})
        if sid:
            req.add_header("X-Transmission-Session-Id", sid)
        try:
            return json.load(urllib.request.urlopen(req, timeout=10))
        except urllib.error.HTTPError as e:
            if e.code == 409:
                sid = e.headers.get("X-Transmission-Session-Id")
                continue
            raise
t = rpc("torrent-get", fields=["id"])
for row in t["arguments"]["torrents"]:
    rpc("torrent-set", ids=[row["id"]], **{"peer-limit": 200})
PY
  fi

  tr_remote -l || true

  if [ "$WAIT_DOWNLOAD" -eq 1 ]; then
    log 'Esperando a que la descarga llegue al 100 % (Ctrl-C para salir; Transmission sigue en segundo plano)...'
    while :; do
      local info
      info=$(tr_remote -t 1 -i 2>/dev/null || true)
      if printf '%s\n' "$info" | grep -q 'Percent Done: 100.0%'; then
        log 'Descarga completada al 100 %.'
        break
      fi
      printf '%s\n' "$info" | grep -E 'Percent Done:|ETA:|Download Speed:|Peers:' || true
      sleep 60
    done
  fi
  log 'Transmission listo. WebUI local: http://127.0.0.1:9091/transmission/web/ (solo accesible en localhost o con túnel SSH).'
}

# ---------------------------------------------------------------------------
# Fase 2: PengVIn (build compatible con glibc de SteamOS)
# ---------------------------------------------------------------------------
stage_pengvin() {
  log 'Fase 2: PengVIn (bundle prebuilt del release si existe; si no, build Ubuntu 24.04 glibc 2.39)'
  mkdir -p "$BASE" "$SCRIPTS_DIR" "$LOGS_DIR"

  # 1) ¿Ya está instalado exactamente el binario del release?
  if [ -x "$PV_BIN" ] && [ "$(sha256sum "$PV_BIN" | awk '{print $1}')" = "$PENGVIN_SHA256" ]; then
    log "PengVIn del release ya instalado y verificado (sha256 OK): $("$PV_BIN" --version 2>/dev/null || echo 'no ejecuta')"
    return 0
  fi

  # 2) Bundle prebuilt local o descargable con gh autenticado (repo privado)
  local prebuilt="" cand
  for cand in "${PENGVIN_PREBUILT:-}" "$BASE/$PENGVIN_ASSET" "$HOME/$PENGVIN_ASSET" "$BASE/releases/$PENGVIN_ASSET"; do
    [ -n "$cand" ] && [ -f "$cand" ] || continue
    if [ "$(sha256sum "$cand" | awk '{print $1}')" = "$PENGVIN_SHA256" ]; then
      prebuilt=$cand
      break
    fi
    warn "Ignorando $cand: sha256 no coincide con el release."
  done
  if [ -z "$prebuilt" ] && [ "$FORCE_BUILD" -ne 1 ] && command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    log "Descargando bundle prebuilt $GH_TAG con gh..."
    mkdir -p "$BASE/releases"
    if gh release download "$GH_TAG" --repo "$GH_REPO" --pattern "$PENGVIN_ASSET" --dir "$BASE/releases" >/dev/null 2>&1; then
      cand="$BASE/releases/$PENGVIN_ASSET"
      [ "$(sha256sum "$cand" | awk '{print $1}')" = "$PENGVIN_SHA256" ] && prebuilt=$cand
    fi
  fi

  if [ -n "$prebuilt" ] && [ "$FORCE_BUILD" -ne 1 ]; then
    log "Usando bundle prebuilt verificado (sin compilar): $prebuilt"
    "$prebuilt" --version || die 'El binario prebuilt no arranca en este sistema (¿glibc?).'
    if [ -d "$SRC_DIR/.git" ]; then
      "$prebuilt" install --source "$SRC_DIR"
    else
      "$prebuilt" install
    fi
    [ -x "$PV_BIN" ] || die "No se instaló $PV_BIN"
    "$PV_BIN" --version
    log 'PengVIn instalado desde bundle prebuilt y verificado en host.'
    return 0
  fi

  # 3) Build local (Ubuntu 24.04 / glibc 2.39)
  command -v git >/dev/null || die 'Falta git.'
  command -v distrobox >/dev/null || die 'Falta distrobox (SteamOS lo trae).'
  command -v podman >/dev/null || die 'Falta podman (SteamOS lo trae).'
  mkdir -p "$PV_BUILD_BASE"

  if [ ! -d "$SRC_DIR/.git" ]; then
    git clone "$PENGVIN_REPO" "$SRC_DIR"
  fi
  if ! git -C "$SRC_DIR" cat-file -e "$PENGVIN_COMMIT^{commit}" 2>/dev/null; then
    git -C "$SRC_DIR" fetch -q origin
  fi
  git -C "$SRC_DIR" checkout -q "$PENGVIN_COMMIT"
  [ "$(git -C "$SRC_DIR" rev-parse HEAD)" = "$PENGVIN_COMMIT" ] || die "HEAD no coincide con $PENGVIN_COMMIT"

  local inner="$SCRIPTS_DIR/_pengvin_u24_build.sh"
  cat > "$inner" <<'INNER'
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
sudo -n apt-get update -qq
sudo -n apt-get install -y -qq --no-install-recommends \
  build-essential git curl ca-certificates python3 python3-numpy glslang-tools \
  ninja-build cmake unzip p7zip-full pkg-config \
  libvulkan-dev libwayland-dev libwayland-bin libxkbcommon-dev libxkbcommon-x11-dev \
  libxcb1-dev libx11-dev libxshmfence-dev libxrandr-dev libxcursor-dev libxi-dev \
  libxss-dev libasound2-dev libpulse-dev libpipewire-0.3-dev \
  libfontconfig1-dev libudev-dev libdrm-dev

export CARGO_HOME="$HOME/.local/share/pv-u24/cargo"
export RUSTUP_HOME="$HOME/.local/share/pv-u24/rustup"
export PATH="$CARGO_HOME/bin:$PATH"
if [ ! -x "$CARGO_HOME/bin/cargo" ]; then
  curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain 1.100.1 --no-modify-path
fi
cd "$HOME/Games/GTAVI/PengVIn"
export CARGO_TARGET_DIR="$HOME/.local/share/pv-u24/target"
cargo build --release --locked -p pengvin --no-default-features --features launcher
"$CARGO_TARGET_DIR/release/pengvin" --version
INNER
  chmod +x "$inner"

  if ! box_exists "$PENGVIN_BOX"; then
    distrobox create --yes --name "$PENGVIN_BOX" --image "$PENGVIN_IMAGE"
  fi
  distrobox enter -n "$PENGVIN_BOX" -- bash "$inner"

  local built="$PV_TARGET/release/pengvin"
  [ -x "$built" ] || die "No se encontró el binario compilado en $built"
  if ! "$built" --version; then
    die 'El binario compilado no arranca en SteamOS (¿glibc más nueva?). Revisa la imagen del contenedor.'
  fi
  log 'Binario compatible con SteamOS; instalando versión + shortcut...'
  "$built" install --source "$SRC_DIR"

  [ -x "$PV_BIN" ] || die "No se instaló $PV_BIN"
  "$PV_BIN" --version

  if [ "$KEEP_BOXES" -ne 1 ]; then
    log 'Borrando contenedores de compilación (el runtime ya es nativo)...'
    distrobox rm -f "$PENGVIN_BOX" >/dev/null 2>&1 || true
    distrobox rm -f "$PENGVIN_OLD_BOX" >/dev/null 2>&1 || true
    log 'Limpiando artefactos de compilación (~10 GB)...'
    rm -rf "$PV_BUILD_BASE" "$PV_DATA/staging" "$PV_DATA/src"
  else
    log 'Contenedores y artefactos conservados (--keep-boxes).'
  fi
  log 'PengVIn instalado y verificado en host.'
}

# ---------------------------------------------------------------------------
# Fase 3: optimizaciones para RDNA2 / Steam Deck
# ---------------------------------------------------------------------------
stage_optimize() {
  log 'Fase 3: config de PengVIn para RDNA2/Steam Deck + FSR 4'
  [ -x "$PV_BIN" ] || die "PengVIn no está instalado en $PV_BIN; corre --stage pengvin primero."
  mkdir -p "$CONFIG_DIR"
  if [ -f "$CONFIG_FILE" ]; then
    cp "$CONFIG_FILE" "$CONFIG_FILE.bak.$(date +%Y%m%d-%H%M%S)"
  fi
  cat > "$CONFIG_FILE" <<EOF
# Generado por gta-vi-steamos-setup.sh
game = "$GAME_DIR"

[title]
console = "series-s"
skip_press_play = true
splash = false
fast_simulation = true
fast_lighting = true

[graphics]
preset = "handheld"

[display]
upscaler = "fsr4"
upscaler_quality = "balanced"
ray_tracing = "off"
frame_generation = "fsr"
menu_frame_rate = "30"
depth_of_field = false
heat_haze = false
texture_detail = "half"
small_objects = "fewer"
vignette = false
perf_hud = "mini"

[run]
precompile = "all"
warm_objects = true
keep_free = "8G"
swap_max = "2G"
EOF
  log "Config escrita en $CONFIG_FILE"

  log 'Descargando componentes FSR 4 (DLLs de AMD para PengVIn)...'
  "$PV_BIN" setup fsr4 || warn 'setup fsr4 falló; se puede reintentar luego con: pengvin setup fsr4'

  log 'Validando config con pengvin run --dry-run...'
  local out code
  set +e
  out=$("$PV_BIN" run --game "$GAME_DIR" --dry-run 2>&1)
  code=$?
  set -e
  printf '%s\n' "$out" | head -60
  case "$code" in
    0) log 'Config válida y juego detectado.' ;;
    13) log 'Config válida; el juego aún no está instalado (exit 13).' ;;
    2) die 'Config inválida (exit 2); revisa el output de dry-run.' ;;
    *) warn "dry-run devolvió código $code; revisa el output." ;;
  esac
}

# ---------------------------------------------------------------------------
# Fase 4: finalizar (solo tras instalar el repack manualmente)
# ---------------------------------------------------------------------------
stage_finish() {
  log 'Fase 4: finalización'
  if [ ! -f "$GAME_DIR/game_scarlett_master.exe" ]; then
    cat <<EOF
El juego todavía no está instalado en:
  $GAME_DIR/game_scarlett_master.exe

Pasos manuales (instalador Windows del repack bajo Proton/umu, necesita pantalla):
  1. Espera a que la descarga llegue al 100 % (o ejecuta con --wait-download).
  2. Abre el instalador del repack (setup-alt.exe recomendado) con Proton/umu.
  3. Instálalo en: $BASE  (debe quedar $GAME_DIR/game_scarlett_master.exe)
  4. Pasa el integrity check del instalador.
  5. Ejecuta de nuevo: bash $0 --stage finish --clean-repack
EOF
    return 0
  fi

  log "Juego detectado: $(du -sh "$GAME_DIR" | cut -f1) en $GAME_DIR"
  if [ "$CLEAN_REPACK" -eq 1 ]; then
    log "Borrando repack en $PARTS_DIR ..."
    rm -rf "$PARTS_DIR"/*
    log "Repack borrado. Libre: $(free_gb) GB"
  elif [ -t 0 ]; then
    printf '¿Borrar el repack de %s? [s/N] ' "$PARTS_DIR"
    read -r ans
    case "$ans" in
      s|S|y|Y) rm -rf "$PARTS_DIR"/*; log "Repack borrado. Libre: $(free_gb) GB" ;;
      *) log 'Repack conservado.' ;;
    esac
  else
    log 'Repack conservado (usa --clean-repack para borrarlo).'
  fi

  if [ -x "$PV_BIN" ]; then
    log 'Validación final de PengVIn (dry-run)...'
    set +e
    "$PV_BIN" run --game "$GAME_DIR" --dry-run >/dev/null 2>&1
    local code=$?
    set -e
    [ "$code" -eq 0 ] && log 'PengVIn listo: config y juego validados.' || warn "dry-run devolvió $code"
  fi

  cat <<EOF

=====================================================================
Listo. Lánzalo desde Steam (shortcut PengVIn) o directamente:
  $PV_BIN gui
Primer arranque: warm-up de shaders (10+ min en Z2 Go), no lo cierres.
WebUI Transmission: http://127.0.0.1:9091/transmission/web/
Para quitar Transmission al acabar: flatpak uninstall --user $TR_APP
=====================================================================
EOF
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
while [ $# -gt 0 ]; do
  case "$1" in
    --stage)
      STAGE="${2:-}"; [ -n "$STAGE" ] || die '--stage requiere un valor'; shift 2 ;;
    --wait-download) WAIT_DOWNLOAD=1; shift ;;
    --clean-repack) CLEAN_REPACK=1; shift ;;
    --keep-boxes) KEEP_BOXES=1; shift ;;
    --force) FORCE=1; shift ;;
    --force-build) FORCE_BUILD=1; shift ;;
    --min-free-gb)
      MIN_FREE_GB="${2:-}"; [ -n "$MIN_FREE_GB" ] || die '--min-free-gb requiere un número'; shift 2 ;;
    -h|--help) usage ;;
    *) die "Opción desconocida: $1 (usa --help)" ;;
  esac
done

case "$STAGE" in
  all)
    stage_prep
    stage_torrent
    stage_pengvin
    stage_optimize
    stage_finish
    ;;
  prep) stage_prep ;;
  torrent) stage_torrent ;;
  pengvin) stage_pengvin ;;
  optimize) stage_optimize ;;
  finish) stage_finish ;;
  *) die "Stage inválido: $STAGE (prep|torrent|pengvin|optimize|finish|all)" ;;
esac
