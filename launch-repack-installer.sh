#!/usr/bin/env bash
# launch-repack-installer.sh
# Lanza el instalador GUI de FitGirl (setup.exe) en la Steam Deck con umu + Proton.
# Ejecutar en Konsole dentro del MODO ESCRITORIO (necesita DISPLAY/WAYLAND_DISPLAY).
set -euo pipefail

BASE="$HOME/Games/GTAVI"
PARTS="$BASE/parts/Grand Theft Auto VI [FitGirl XSX Repack]"
SETUP="$PARTS/setup.exe"

[ -f "$SETUP" ] || { echo "ERROR: no existe $SETUP (¿descarga incompleta?)"; exit 1; }
[ "$(id -u)" -ne 0 ] || { echo "ERROR: no ejecutar como root"; exit 1; }

# Proton: por defecto Proton Experimental de Steam; se puede sobreescribir con PROTONPATH=...
export PROTONPATH="${PROTONPATH:-$HOME/.local/share/Steam/steamapps/common/Proton - Experimental}"
if [ ! -d "$PROTONPATH" ]; then
  ALT="$HOME/.local/share/Steam/compatibilitytools.d/proton-fsr4-lite"
  if [ -d "$ALT" ]; then
    export PROTONPATH="$ALT"
  else
    echo "ERROR: no encuentro Proton en: $PROTONPATH ni $ALT"; exit 1
  fi
fi

# Prefijo desechable para el instalador (no contamina otros)
export GAMEID="${GAMEID:-gtavi-installer}"
export WINEPREFIX="${WINEPREFIX:-$HOME/Games/umu/$GAMEID}"
export STORE=""
mkdir -p "$(dirname "$WINEPREFIX")"

# umu-run instalado en ~/bin por el usuario; si no existe, intenta PATH
UMU="${UMU_RUN:-$HOME/bin/umu-run}"
[ -x "$UMU" ] || UMU="$(command -v umu-run || true)"
[ -n "$UMU" ] && [ -x "$UMU" ] || { echo "ERROR: no encontro umu-run (esperado en ~/bin/umu-run)"; exit 1; }

cat <<EOF
Instalador FitGirl
  setup.exe: $SETUP
  Proton:    $PROTONPATH
  Prefijo:   $WINEPREFIX (desechable)

En el instalador:
  - Carpeta de destino: Z:\\home\\deck\\Games\\GTAVI
  - Instala completo (no hace falta marcar idiomas extra: el juego usa su propio selector)
  - Al terminar, comprueba: $BASE/game/game_scarlett_master.exe
  - Luego: bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage finish --clean-repack
EOF

exec "$UMU" "$SETUP"
