#!/usr/bin/env bash
# gta-vi-steamos-setup.sh
# Automatiza la preparación de GTA VI (Xbox Series Recompile) en SteamOS con PengVIn nativo.
#
# Ejecutar EN LA STEAM DECK como usuario "deck" (sin sudo):
#   bash gta-vi-steamos-setup.sh [opciones]
#
# Opciones:
#   --stage <prep|torrent|pengvin|optimize|install|finish|decky|all>  Fase (por defecto: all)
#   --wait-download        Espera a que Transmission termine la descarga (100 %)
#   --clean-repack         En finish: borra parts/ sin preguntar (destructivo)
#   --keep-boxes           No borra los contenedores Distrobox al terminar el build
#   --force                Continúa aunque falte espacio o falle una comprobación
#   --force-build          Ignora el bundle prebuilt del release y compila localmente
#   --pengvin-ref <ref>    Rama/commit de PengVIn a compilar (por defecto: main)
#   --clean-caches         En finish: borra cachés de shaders de PengVIn/Mesa/Steam antes de reiniciar
#   --min-free-gb <N>      Espacio libre mínimo antes de descargar (por defecto 360)
#   -h, --help
#
# Orden de --stage all:
#   1. prep      Auditoría, carpetas, backup de shortcuts.vdf, inhibidor de suspensión y espacio
#   2. torrent   Flatpak Transmission (daemon + systemd --user), settings, magnet, peers
#   3. pengvin   Compila PengVIn en Ubuntu 24.04 (glibc 2.39), instala, construye el RADV
#                parcheado (pengvin setup mesa) dentro del mismo contenedor y limpia artefactos
#   4. optimize  Config RDNA2/handheld (FG off por defecto) + FSR 4 + validación dry-run
#   5. finish    Exige juego completo, borra el repack, exige dry-run=0 y crea el shortcut de
#                Steam (shortcuts.vdf con permisos 755, arte de librería, reinicio seguro)
#   6. install   Opcional: verifica MD5 del repack y lanza el instalador FitGirl headless
#                (gamescope virtual + umu/Proton Experimental) con watcher que finaliza y limpia
#   7. decky     Opcional (pide sudo): instala SimpleDeckyTDP V1.0.8 en Decky Loader
#
# Requisitos: SteamOS con distrobox+podman+flatpak+git (ya vienen de fábrica); curl, python3, 7z.
# Aprendizajes Legion Go S (Z2 Go): el instalador FitGirl debe ir headless y sin límite de RAM;
# los diálogos QuickSFV/dxwebsetup se atascan sin pantalla; el RADV de PengVIn se construye con
# `pengvin setup mesa`; frame_generation=fsr produce chispas blancas en el pelo (usar off).
# Legal: úsalo solo con una copia de GTA VI que poseas legalmente.
set -euo pipefail

# ---------------------------------------------------------------------------
# Configuración
# ---------------------------------------------------------------------------
MAGNET='magnet:?xt=urn:btih:00D4FB6A08723291E813E590AF693EA10214E3ED&dn=Grand+Theft+Auto+VI+%28v1.0.2.1+Xbox+Series+Recompile+%2B+Americas+Launcher%2C+MULTi13%29+%5BFitGirl+Repack%5D&tr=udp%3A%2F%2Fopentor.net%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.opentrackr.org%3A1337%2Fannounce&tr=udp%3A%2F%2Ftracker.torrent.eu.org%3A451%2Fannounce&tr=udp%3A%2F%2Ftracker.qu.ax%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.fnix.net%3A6969%2Fannounce&tr=udp%3A%2F%2Fevan.im%3A6969%2Fannounce&tr=udp%3A%2F%2Fmartin-gebhardt.eu%3A25%2Fannounce&tr=https%3A%2F%2Fshahidrazi.online%3A443%2Fannounce&tr=http%3A%2F%2Fwegkxfcivgx.ydns.eu%3A80%2Fannounce&tr=http%3A%2F%2Flucke.fenesisu.moe%3A6969%2Fannounce&tr=udp%3A%2F%2Fextracker.dahrkael.net%3A6969%2Fannounce&tr=https%3A%2F%2Ftracker.alaskantf.com%3A443%2Fannounce&tr=https%3A%2F%2Ftracker.qingwa.pro%3A443%2Fannounce&tr=udp%3A%2F%2Ftracker.playground.ru%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.opentrackr.org%3A1337%2Fannounce&tr=http%3A%2F%2Ftracker.openbittorrent.com%3A80%2Fannounce&tr=udp%3A%2F%2Fopentracker.i2p.rocks%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.internetwarriors.net%3A1337%2Fannounce&tr=udp%3A%2F%2Ftracker.leechers-paradise.org%3A6969%2Fannounce&tr=udp%3A%2F%2Fcoppersurfer.tk%3A6969%2Fannounce&tr=udp%3A%2F%2Ftracker.zer0day.to%3A1337%2Fannounce'

PENGVIN_REPO='https://oak.radicle.garden/rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b.git'
PENGVIN_COMMIT="${PENGVIN_COMMIT:-}"   # vacío = último commit de PENGVIN_REF
PENGVIN_RID='rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b'
PENGVIN_BOX='pengvin-u24'
PENGVIN_IMAGE='docker.io/library/ubuntu:24.04'
PENGVIN_OLD_BOX='pengvin'
PENGVIN_REF="${PENGVIN_REF:-main}"
STEAM_CFG_DIR=''
GH_REPO='SobusaDriver/gta-vi-steamos'
GH_TAG='pengvin-0.3.3-curated-aabb0e04'
PENGVIN_ASSET='pengvin-0.3.3-curated-aabb0e04-linux-x86_64-glibc2.39'
PENGVIN_SHA256='04789ccd3cbd9dcc6b0b21d853623100e498b9a34d83b9e5a2d42bc0da71614f'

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
CLEAN_CACHES=0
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

ensure_keep_awake() {
  if systemctl --user is-active --quiet gtavi-keep-awake 2>/dev/null; then return 0; fi
  systemd-run --user --unit=gtavi-keep-awake --collect \
    systemd-inhibit --what=idle:sleep:handle-lid-switch --who=gtavi-setup \
    --why='Installing/configuring GTA VI (PengVIn)' --mode=block sleep infinity \
    >/dev/null 2>&1 || warn 'No se pudo activar el inhibidor de suspensión.'
}

steam_config_dir() {
  local d
  for d in "$HOME"/.local/share/Steam/userdata/*/config; do
    [ -d "$d" ] && [ -f "$d/shortcuts.vdf" ] && { printf '%s\n' "$d"; return 0; }
  done
  return 1
}

# Construye el RADV parcheado de PengVIn dentro de Distrobox (SteamOS es inmutable).
ensure_radv_driver() {
  local icd="$PV_DATA/deps/mesa-inst/share/vulkan/icd.d/radeon_icd.x86_64.json"
  if [ -f "$icd" ] && "$PV_BIN" setup --dry-run 2>/dev/null | grep -q 'mesa.*current'; then
    log 'RADV parcheado de PengVIn ya instalado y vigente.'
    return 0
  fi
  [ -x "$PV_BIN" ] || die "PengVIn no está instalado en $PV_BIN"
  command -v distrobox >/dev/null || die 'Falta distrobox para construir el RADV de PengVIn.'
  if ! box_exists "$PENGVIN_BOX"; then
    distrobox create --yes --name "$PENGVIN_BOX" --image "$PENGVIN_IMAGE" >/dev/null
  fi
  local deps="$SCRIPTS_DIR/_pengvin_mesa_deps.sh"
  cat > "$deps" <<'DEPS'
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
sudo -n apt-get update -qq
sudo -n apt-get install -y -qq --no-install-recommends \
  build-essential git curl ca-certificates python3 python3-venv pkg-config ninja-build \
  glslang-tools make flex bison libxcb1-dev libxcb-randr0-dev libx11-xcb-dev \
  libxcb-dri3-dev libxcb-present-dev libxcb-shm0-dev libxcb-sync-dev libxshmfence-dev \
  libxcb-xfixes0-dev libxrandr-dev libwayland-dev libexpat1-dev zlib1g-dev
DEPS
  chmod +x "$deps"
  log 'Preparando dependencias de Mesa en el contenedor (apt)...'
  distrobox enter -n "$PENGVIN_BOX" -- bash "$deps"
  log 'Construyendo RADV parcheado de PengVIn (pengvin setup mesa; ~2 min)...'
  distrobox enter -n "$PENGVIN_BOX" -- "$PV_BIN" setup mesa \
    || die 'pengvin setup mesa falló; reintenta con red y espacio libres.'
  [ -f "$icd" ] || die "No se encontró el ICD de RADV en $icd"
  log 'RADV parcheado instalado y verificado.'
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
  ensure_keep_awake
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
    ensure_radv_driver
    if [ "$KEEP_BOXES" -ne 1 ]; then
      distrobox rm -f "$PENGVIN_BOX" >/dev/null 2>&1 || true
      rm -rf "$PV_BUILD_BASE"
    fi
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
    git clone -q "$PENGVIN_REPO" "$SRC_DIR"
  fi
  git -C "$SRC_DIR" fetch -q origin
  if [ -n "$PENGVIN_COMMIT" ]; then
    git -C "$SRC_DIR" checkout -q "$PENGVIN_COMMIT"
    [ "$(git -C "$SRC_DIR" rev-parse HEAD)" = "$(git -C "$SRC_DIR" rev-parse "$PENGVIN_COMMIT")" ] || die "HEAD no coincide con $PENGVIN_COMMIT"
  else
    git -C "$SRC_DIR" checkout -q -B "build-$(printf '%s' "$PENGVIN_REF" | tr '/' '-')" "origin/$PENGVIN_REF" \
      || die "No se pudo hacer checkout de origin/$PENGVIN_REF"
  fi
  log "Compilando PengVIn ($PENGVIN_REF) en commit $(git -C "$SRC_DIR" rev-parse --short HEAD)..."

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
  ensure_radv_driver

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

[graphics]
preset = "handheld"

[display]
upscaler = "fsr4"
upscaler_quality = "balanced"
# FSR4 en RDNA2: auto (AMD elige) / int8_rdna2 / lite / fp8 (no usar en RDNA2)
# fsr4_model = "int8_rdna2"
ray_tracing = "off"
# off evita las chispas blancas documentadas con Frame Generation en PengVIn 0.3.x
frame_generation = "off"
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
  ensure_radv_driver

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
    11) die 'dry-run=11: falta el RADV parcheado (deps/mesa-inst). Corre --stage pengvin.' ;;
    *) warn "dry-run devolvió código $code; revisa el output." ;;
  esac
}

# ---------------------------------------------------------------------------
# Fase 4: finalizar (solo tras instalar el repack manualmente)
# ---------------------------------------------------------------------------
stage_install() {
  log 'Fase instalación: repack FitGirl headless (gamescope virtual + umu/Proton)'
  local setup
  setup=$(find "$PARTS_DIR" -maxdepth 2 -type f -name setup.exe 2>/dev/null | head -1)
  [ -n "$setup" ] || die "No se encontró setup.exe dentro de $PARTS_DIR (¿descarga incompleta?)"
  [ -x "$SCRIPTS_DIR/install-repack-headless.sh" ] || die "Falta $SCRIPTS_DIR/install-repack-headless.sh (copia los helpers del repo)."
  [ -x "$SCRIPTS_DIR/watch-finalize.sh" ] || die "Falta $SCRIPTS_DIR/watch-finalize.sh (copia los helpers del repo)."

  local md5file
  md5file=$(find "$PARTS_DIR" -maxdepth 3 -type f -path '*/MD5/fitgirl-bins.md5' 2>/dev/null | head -1)
  if [ -n "$md5file" ]; then
    log "Verificando MD5 de los .bin del repack ($md5file)..."
    (cd "$(dirname "$md5file")" && md5sum -c "$(basename "$md5file")") > "$LOGS_DIR/bins-md5.log" 2>&1 \
      || die "MD5 de los .bin FALLÓ; no relances el instalador (re-descarga el repack). Log: $LOGS_DIR/bins-md5.log"
    log 'MD5 de todos los .bin OK.'
  else
    warn 'No se encontró MD5/fitgirl-bins.md5; continúo sin verificación MD5.'
  fi

  ensure_keep_awake
  : > "$LOGS_DIR/repack-install.log"; : > "$LOGS_DIR/finalize.log"
  log 'Lanzando instalador silencioso en segundo plano (puede tardar 4-5 h)...'
  systemd-run --user --unit=gtavi-repack-install --collect bash -c \
    "$SCRIPTS_DIR/install-repack-headless.sh >> $LOGS_DIR/repack-install.log 2>&1; echo UNIT_EXIT:\$? >> $LOGS_DIR/repack-install.log"
  systemd-run --user --unit=gtavi-finalize-watch --collect bash "$SCRIPTS_DIR/watch-finalize.sh"
  log 'Instalador y watcher activos. Progreso: bash ~/Games/GTAVI/scripts/progress.sh --watch 15'
  log 'El instalador headless cierra automáticamente los diálogos atascados de QuickSFV/dxwebsetup.'
}

stage_decky() {
  log 'Fase Decky: SimpleDeckyTDP (TDP, EPP CPU/GPU, CPU boost, GPU)'
  mkdir -p "$BASE/releases"
  local tmp url
  tmp=$(mktemp -d)
  url=$(curl -fsSL https://api.github.com/repos/aarron-lee/SimpleDeckyTDP/releases/latest \
    | python3 -c "import sys,json; d=json.load(sys.stdin); print([a['browser_download_url'] for a in d['assets'] if a['name']=='SimpleDeckyTDP.zip'][0])") \
    || die 'No se pudo consultar el último release de SimpleDeckyTDP.'
  curl -fsSL "$url" -o "$tmp/SimpleDeckyTDP.zip" || die 'No se pudo descargar SimpleDeckyTDP.'
  log "Descargado: $url"
  if sudo -n true 2>/dev/null; then
    sudo 7z x -y "$tmp/SimpleDeckyTDP.zip" -o"$HOME/homebrew/plugins" >/dev/null
    sudo systemctl restart plugin_loader.service
    sleep 3
    configure_decky_tdp
    log 'SimpleDeckyTDP instalado, plugin_loader reiniciado y perfil TDP 33 W / boost / EPP performance aplicado.'
  else
    mkdir -p "$HOME/homebrew-plugins-staging"
    7z x -y "$tmp/SimpleDeckyTDP.zip" -o"$HOME/homebrew-plugins-staging" >/dev/null
    warn 'Se necesita tu contraseña de sudo una vez. Ejecuta en la Deck:'
    printf '\n  sudo 7z x -y %s -o/home/deck/homebrew/plugins && sudo systemctl restart plugin_loader.service\n\n' "$tmp/SimpleDeckyTDP.zip"
    log 'Luego: QAM -> Decky -> SimpleDeckyTDP. Valores recomendados Z2 Go: TDP 33 W, CPU Boost ON, EPP performance para compilar shaders / balance_power para jugar, GPU BALANCE.'
  fi
  rm -rf "$tmp"
}

clean_shader_caches() {
  log 'Borrando cachés de shaders (PengVIn, Mesa y Steam appid 4139931260)...'
  local before
  before=$(du -shc "$HOME/.cache/PengVIn" "$HOME"/.cache/mesa_shader_cache* "$HOME"/.cache/radv_builtin_shaders* \
      "$HOME/.local/share/Steam/steamapps/shadercache/4139931260" 2>/dev/null | tail -1 | awk '{print $1}' || true)
  rm -rf "$HOME/.cache/PengVIn" "$HOME"/.cache/mesa_shader_cache* "$HOME"/.cache/radv_builtin_shaders* \
      "$HOME/.local/share/Steam/steamapps/shadercache/4139931260"
  log "Cachés de shaders borradas (${before:-0})."
}

configure_decky_tdp() {
  local s="$HOME/homebrew/settings/SimpleDeckyTDP/settings.json"
  [ -f "$s" ] || return 0
  python3 - "$s" <<'PYJSON' || warn 'No se pudo ajustar el perfil de SimpleDeckyTDP; configúralo en QAM.'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
prof = d.setdefault("tdpProfiles", {}).setdefault("default", {})
prof["tdp"] = 33
prof["cpuBoost"] = True
prof["gpuMode"] = "BALANCE"
prof.setdefault("powerControls", {}).setdefault("amd-pstate-epp", {})["epp"] = "performance"
json.dump(d, open(p, "w"), indent=4)
print("SimpleDeckyTDP: TDP 33 W, CPU Boost ON, EPP performance, GPU BALANCE")
PYJSON
}

stage_finish() {
  log 'Fase 4: finalización'
  if [ ! -f "$GAME_DIR/game_scarlett_master.exe" ]; then
    cat <<EOF
El juego todavía no está instalado en:
  $GAME_DIR/game_scarlett_master.exe

Pasos:
  1. Descarga FitGirl (stage torrent) y verifica MD5 de los .bin.
  2. Lanza la instalación headless: bash $0 --stage install
  3. Espera a que el watcher ejecute finish --clean-repack (o relánzalo tú).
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
    if [ "$code" -eq 0 ]; then
      log 'PengVIn listo: config, juego y RADV parcheado validados (dry-run=0).'
    elif [ "$code" -eq 11 ]; then
      warn 'dry-run=11: falta el RADV parcheado. Corre: bash $0 --stage pengvin (o pengvin setup mesa en Distrobox).'
    else
      warn "dry-run devolvió $code; revisa: $PV_BIN run --game $GAME_DIR --dry-run"
    fi
  fi

  # Shortcut limpio de Steam (shortcuts.vdf debe quedar 755 o Steam lo resetea)
  local cfg=""
  cfg=$(steam_config_dir 2>/dev/null || true)
  if [ -n "$cfg" ] && [ -f "$SCRIPTS_DIR/add-steam-shortcut.py" ]; then
    log 'Creando/actualizando shortcut "Grand Theft Auto VI" y arte en Steam...'
    local masked=0
    if systemctl --user is-active --quiet steam-launcher.service 2>/dev/null; then
      systemctl --user mask --runtime steam-launcher.service >/dev/null 2>&1 && masked=1 || true
      systemctl --user stop steam-launcher.service >/dev/null 2>&1 || true
      local i
      for i in $(seq 1 40); do
        pgrep -x steam >/dev/null || pgrep -x steamwebhelper >/dev/null || break
        sleep 1
      done
      sleep 3
    fi
    python3 "$SCRIPTS_DIR/add-steam-shortcut.py" || warn 'No se pudo escribir shortcuts.vdf.'
    if [ "$masked" -eq 1 ]; then
      systemctl --user unmask --runtime steam-launcher.service >/dev/null 2>&1 || true
      systemctl --user start steam-launcher.service >/dev/null 2>&1 || true
      sleep 2
    fi
  else
    warn "Falta $SCRIPTS_DIR/add-steam-shortcut.py o shortcuts.vdf; añade el juego a Steam manualmente."
  fi

  if [ "$CLEAN_CACHES" -eq 1 ]; then clean_shader_caches; fi
  systemctl --user stop gtavi-keep-awake 2>/dev/null || true

  cat <<EOF

=====================================================================
Listo. Lánzalo desde Steam (shortcut "Grand Theft Auto VI") o:
  $PV_BIN gui
Primer arranque: warm-up de shaders (~5-10 min en Z2 Go); no lo cierres.
SimpleDeckyTDP: TDP 33 W, CPU Boost ON, GPU BALANCE;
  EPP performance al compilar shaders / balance_power para jugar.
  FSR4 Model en RDNA2: Auto, INT8 (RDNA 2) o Lite (nunca FP8).
  Si ves chispas blancas en el pelo: Frame Generation OFF (ya es el default del script).
WebUI Transmission (si sigue instalado): http://127.0.0.1:9091/transmission/web/
Para quitar Transmission: flatpak uninstall --user $TR_APP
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
    --pengvin-ref)
      PENGVIN_REF="${2:-}"; [ -n "$PENGVIN_REF" ] || die '--pengvin-ref requiere un valor'; shift 2 ;;
    --clean-caches) CLEAN_CACHES=1; shift ;;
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
  install) stage_install ;;
  finish) stage_finish ;;
  decky) stage_decky ;;
  *) die "Stage inválido: $STAGE (prep|torrent|pengvin|optimize|install|finish|decky|all)" ;;
esac
