# GTA VI en SteamOS con PengVIn

Runbook y script de automatización para ejecutar GTA VI (dump/recompilación Xbox Series v1.0.2.1) en SteamOS/Steam Deck con **PengVIn 0.3.3** (runtime nativo Linux Vulkan/RADV, sin Wine ni Proton).

> **Aviso legal:** el material es para uso personal con una copia de GTA VI que poseas legalmente. Los repacks, launchers y recompiladores son proyectos comunitarios de terceros; Rockstar no ofrece versión oficial PC/Linux. No distribuyas contenido del juego ni enlaces de descarga.

## Contenido

- [`GTA-VI-STEAMOS.md`](GTA-VI-STEAMOS.md) — documento completo: contexto, hardware, requisitos, decisiones y porqués, procedimiento fase a fase, optimizaciones para RDNA2/Steam Deck, integración Steam/Decky, troubleshooting y estado.
- [`gta-vi-steamos-setup.sh`](gta-vi-steamos-setup.sh) — automatización en la Deck (usuario `deck`, sin `sudo`) con el magnet del repack FitGirl #7381 incluido.
- [`launch-repack-installer.sh`](launch-repack-installer.sh) — lanza el instalador GUI `setup.exe` de FitGirl con umu + Proton en Modo Escritorio.
- [`progress.sh`](progress.sh) — muestra el progreso de la instalación silenciosa por SSH o en Konsole (tamaño de `game/`, %, velocidad, ETA, estado del watcher).
- [`PENGVIN-LICENSE`](PENGVIN-LICENSE) y [`PENGVIN-THIRD-PARTY.md`](PENGVIN-THIRD-PARTY.md) — licencia GPL-3.0-or-later y avisos de terceros del runtime PengVIn.

## Release del binario

Release: tag `pengvin-0.3.3-868b0c824a88` (repo privado).

- Asset: `pengvin-0.3.3-868b0c824a88-linux-x86_64-glibc2.39` (ELF x86-64, 417.307.896 bytes)
- Construido desde el commit firmado `868b0c824a88fde6517187d9b02a0397a2e3ffbc` (PengVIn 0.3.3 hotfix, `rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b`) en contenedor `ubuntu:24.04` (glibc 2.39, Rust 1.100.1) para correr en SteamOS 3.9.10 (glibc 2.43) tras el fallo del build Arch (glibc 2.44).
- Verificado en la Deck: `pengvin 0.3.3` arranca nativo sobre SteamOS / RADV RDNA2.
- SHA-256: `d5bd76fd75ee943f96dfc279726cd7caacb527da93c9f1228f7e46c10ca496fc`
- Licencia: GPL-3.0-or-later (ver `PENGVIN-LICENSE`). Código fuente en el commit indicado del repo Radicle de PengVIn.

Instalación manual (con el checkout fuente en `~/Games/GTAVI/PengVIn`):

```bash
sha256sum -c pengvin-0.3.3-868b0c824a88-linux-x86_64-glibc2.39.sha256
chmod +x pengvin-0.3.3-868b0c824a88-linux-x86_64-glibc2.39
./pengvin-0.3.3-868b0c824a88-linux-x86_64-glibc2.39 install --source ~/Games/GTAVI/PengVIn
```

El stage `pengvin` del script **primero** busca el binario prebuilt y solo compila si no lo encuentra:
1. Si `~/.local/share/PengVIn/current/pengvin` ya tiene el SHA-256 del release, sale sin hacer nada.
2. Si existe el asset en `~/Games/GTAVI/`, `~/`, `~/Games/GTAVI/releases/` o `$PENGVIN_PREBUILT`, lo usa tras verificar el SHA-256.
3. Si `gh` está instalado y autenticado, intenta `gh release download pengvin-0.3.3-868b0c824a88 --repo SobusaDriver/gta-vi-steamos --pattern pengvin-0.3.3-868b0c824a88-linux-x86_64-glibc2.39 --dir ~/Games/GTAVI/releases`.
4. Si no hay bundle, compila localmente en `pengvin-u24` (Ubuntu 24.04). `--force-build` fuerza el build local.

Para llevarte el asset a la Deck desde la Mac (repo privado):

```bash
gh release download pengvin-0.3.3-868b0c824a88 --repo SobusaDriver/gta-vi-steamos --dir dist
scp dist/pengvin-0.3.3-868b0c824a88-linux-x86_64-glibc2.39 deck@steamdeck.local:~/Games/GTAVI/
```

## Pesos y espacio

- **Repack descargado:** 147,4 GiB (`158,3 GB` decimales; 37 738 piezas de 4 MiB) — temporal, se borra al terminar la instalación.
- **Juego instalado** (`~/Games/GTAVI/game/`): **208,8 GiB** (~224 GB decimales) según la ficha de FitGirl.
- **PengVIn:** binario **417.307.896 bytes ≈ 398 MiB** (una versión instalada en `~/.local/share/PengVIn/versions/...`) + DLLs FSR 4/FG **~70 MiB** en `deps/fsr4` + config (~1 KB). La caché de shaders (`~/.cache/PengVIn/`, tope por defecto 16 GiB en `run.shader_cache`) crece durante el warm-up y puede sumar varios GiB.
- **Total final con PengVIn** tras borrar el repack: **≈209,3 GiB** (~224,6 GB decimales) + caché de shaders + saves. Pico durante la instalación: ~356 GiB (repack + juego a la vez).

## Uso rápido (en la Legion Go S con SteamOS)

```bash
# Copiar desde tu Mac
scp gta-vi-steamos-setup.sh deck@steamdeck.local:~/Games/GTAVI/scripts/

# Por SSH
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage all --wait-download'
```

Stages: `prep`, `torrent`, `pengvin`, `optimize`, `finish` (o `all`).

- `pengvin` compila en un Distrobox rootless `pengvin-u24` (Ubuntu 24.04, glibc 2.39) para que el binario corra en SteamOS (glibc 2.43); después borra el contenedor.
- `optimize` escribe `~/.config/PengVIn/config.toml` para RDNA2/handheld y descarga FSR 4.
- `finish` requiere haber instalado el repack (setup-alt.exe bajo Proton/umu) y borra `parts/` con `--clean-repack`.

Flags: `--stage`, `--wait-download`, `--clean-repack`, `--keep-boxes`, `--force`, `--min-free-gb N`. Ver `--help`.

## Hardware de referencia

Lenovo **Legion Go S 8ARP1 (SteamOS)**: Ryzen Z2 Go (4C/8T, 3,0→4,3 GHz, 2 MB L2 + 8 MB L3, RDNA2 Rembrandt), 16 GB LPDDR5x-6400, 1 TB M.2 2242, pantalla 8" IPS 1920x1200 120 Hz VRR, batería 55,5 Wh, cargador 65 W USB-C PD 3.0, 2x USB4 40 Gbps, Wi-Fi 6E RZ616. Requiere ~356 GiB libres en el pico (repack 147,4 GiB + instalado 208,8 GiB).


## Instalador del repack (manual, GUI)

Cuando la descarga esté al 100 %, en la Deck pasa a **Modo Escritorio** y ejecuta en Konsole:

```bash
bash ~/Games/GTAVI/scripts/launch-repack-installer.sh
```

- Usa `umu-run` + `Proton - Experimental` (fallback `proton-fsr4-lite`) con prefijo desechable `~/Games/umu/gtavi-installer`.
- En el instalador elige como destino `Z:\home\deck\Games\GTAVI` (debe quedar `~/Games/GTAVI/game/game_scarlett_master.exe`).
- Luego: `bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage finish --clean-repack` para borrar `parts/` y validar PengVIn.


## Ver el progreso de la instalación

El instalador corre silencioso (sin ventana en la pantalla de la Deck). Para verlo:

```bash
# Foto puntual desde la Mac
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/progress.sh'

# En directo desde la Mac (refresca cada 15 s; Ctrl-C para salir)
ssh -t deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/progress.sh --watch 15'

# En la Deck (Modo Escritorio -> Konsole)
bash ~/Games/GTAVI/scripts/progress.sh --watch 15

# Logs
tail -f ~/Games/GTAVI/logs/finalize.log
tail -f ~/Games/GTAVI/logs/repack-install.log
```

La estimación de % usa **208,8 GiB** como tamaño final y el tamaño de `game/`; el instalador no expone un log de progreso propio (Inno log solo registra el wrapper inicial).
