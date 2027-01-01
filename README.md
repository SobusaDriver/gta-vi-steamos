# GTA VI en SteamOS con PengVIn (Legion Go S / Z2 Go)

Runbook y script para ejecutar **GTA VI (dump/recompilación Xbox Series v1.0.2.1)** en **SteamOS** con **PengVIn** (runtime nativo Linux/Vulkan/RADV, sin Wine ni Proton), con todo lo aprendido instalando en una **Lenovo Legion Go S 8ARP1 (Ryzen Z2 Go, RDNA2, 16 GB)**.

> **Aviso legal:** para uso personal con una copia de GTA VI que poseas legalmente. Repacks, launchers y recompiladores son de terceros; Rockstar no ofrece versión oficial PC/Linux. No distribuyas contenido del juego ni enlaces de descarga.

## Contenido

- [`GTA-VI-STEAMOS.md`](GTA-VI-STEAMOS.md) — runbook completo: hardware, decisiones, procedimiento, optimizaciones RDNA2, Steam/Decky, troubleshooting y estado.
- [`gta-vi-steamos-setup.sh`](gta-vi-steamos-setup.sh) — automatización en la Deck por stages: `prep`, `torrent`, `pengvin`, `optimize`, `install`, `finish`, `decky`, `all`.
- [`install-repack-headless.sh`](install-repack-headless.sh) — lanza `setup.exe` de FitGirl **headless** (`gamescope --backend headless` + `umu-run` + Proton Experimental + `/VERYSILENT`) y cierra automáticamente los diálogos atascados de QuickSFV (`Finished`) y `dxwebsetup`.
- [`watch-finalize.sh`](watch-finalize.sh) — watcher post-instalación: comprueba `INSTALLER_EXIT:0`, `game_scarlett_master.exe` y tamaño >190 GiB, limpia el repack y ejecuta `finish`.
- [`progress.sh`](progress.sh) — monitor de progreso/velocidad/ETA por SSH.
- [`launch-repack-installer.sh`](launch-repack-installer.sh) — alternativa GUI del instalador FitGirl en Modo Escritorio.
- [`add-steam-shortcut.py`](add-steam-shortcut.py) — crea/actualiza el shortcut no-Steam **“Grand Theft Auto VI”** en `shortcuts.vdf` (con permisos 755) y su arte en `grid/`.
- [`set-gtavi-grid-art.sh`](set-gtavi-grid-art.sh) — genera el arte del shortcut con el aspecto correcto por slot: wide `920×430` y hero `3840×1240` con la imagen completa sobre fondo blur, y portada vertical `1200×1800` con recorte 2:3.
- [`PENGVIN-LICENSE`](PENGVIN-LICENSE) y [`PENGVIN-THIRD-PARTY.md`](PENGVIN-THIRD-PARTY.md) — GPL-3.0-or-later y avisos de terceros.

## Estado verificado (Legion Go S, SteamOS 3.9.10)

- **Juego:** `~/Games/GTAVI/game/` con **208,8 GiB** (110 archivos) y `game_scarlett_master.exe`; repack FitGirl borrado.
- **PengVIn:** binario nativo glibc 2.39 instalado en `~/.local/share/PengVIn/versions/...` con `current` apuntando al build; **RADV parcheado (`mesa-26.3.1`)** en `deps/mesa-inst`, FSR 4 en `deps/fsr4`; `pengvin run --game ~/Games/GTAVI/game --dry-run` → **exit 0**.
- **Steam:** shortcut “Grand Theft Auto VI” (appid `4139931260`) con arte propio;
- **SimpleDeckyTDP:** instalado v1.0.8; el stage `decky` deja el perfil en TDP 33 W, CPU Boost ON, EPP performance, GPU BALANCE (ajustable en QAM).
- **Métricas reales Z2 Go:** warm-up de shaders **~5 min 20 s** con 8 hilos a **4,34 GHz**, TDP 33 W, PPT ~40 W pico, Tctl ~88 °C. En juego: **~70 FPS reportados por el usuario**, ~28–30 W, Tctl ~60–79 °C (el log de título marcó ~100 FPS en escenas ligeras/menú).
- **Espacio:** ~183 GB libres tras limpiar repack, prefijo umu y contenedores.

## Release del binario curado (recomendado)

- Tag: **`pengvin-0.3.3-curated-aabb0e04`** (repo público).
- Asset: `pengvin-0.3.3-curated-aabb0e04-linux-x86_64-glibc2.39` (484.669.264 bytes, ELF x86-64 glibc 2.39).
- SHA-256: `04789ccd3cbd9dcc6b0b21d853623100e498b9a34d83b9e5a2d42bc0da71614f`.
- Base estable `7bc48e7` (0.3.3 main) + solo parches relevantes: `04279a08` (texturas AMD 16/24 GB), `f61abcff` (pelo al sol / reflejos de hojas) y parte GPU de `8462b442` (hair flashes/reflejos/VRR). Sin mods, experimentos, dstorage, Nouveau/NVK ni los cambios de memoria del bleeding. Incluye RADV parcheado recompilado; probado en Legion Go S (SteamOS 3.9.10) con dry-run=0.
- Release previo bleeding (`pengvin-0.3.3-bleeding-cddec628`) disponible para pruebas, pero el instalador usa el curado. El stage `pengvin` lo descarga con `gh` si no está local, o compila `--pengvin-ref main` con `--force-build`.

## Uso rápido (Deck, usuario `deck`)

Copia los scripts a la Deck:

```bash
scp gta-vi-steamos-setup.sh add-steam-shortcut.py install-repack-headless.sh watch-finalize.sh progress.sh set-gtavi-grid-art.sh \
  deck@steamdeck.local:~/Games/GTAVI/scripts/
```

Flujo recomendado (cada stage es idempotente):

```bash
# 1. Preparación + descarga FitGirl (magnet incluido en el script)
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage prep'
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage torrent --wait-download'

# 2. Instalar GTA VI headless y verificar MD5 de los .bin
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage install'
# progreso:
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/progress.sh --watch 15'

# 3. PengVIn + RADV parcheado + FSR4 + config + shortcut Steam
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage pengvin'
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage optimize'
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage finish --clean-repack --clean-caches'

# 4. Opcional: plugin TDP/EPP en Decky
ssh -t deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage decky'
```

Flags: `--stage <fase>`, `--wait-download`, `--clean-repack`, `--clean-caches` (borra cachés de shaders PengVIn/Mesa/Steam en `finish`), `--keep-boxes`, `--force`, `--force-build`, `--pengvin-ref <rama|commit>` (por defecto `main`), `--min-free-gb N`, `-h`.

## Lo aprendido (resumen)

### 1. Descarga e instalación del repack
- **FitGirl #7381** (~147,4 GiB en `fg-01..06.bin`) se descargó con Transmission Flatpak headless y RPC local `127.0.0.1:9091`.
- **Verifica siempre los MD5** de los `.bin` (`MD5/fitgirl-bins.md5`) antes de instalar. En este caso los 6 `.bin` estaban OK; los errores `ISDone.dll archive data corrupted` o `Exit 253` venían de **Wine/ISDone con poca RAM o workarounds** (`WINE_LARGE_ADDRESS_AWARE=0`, `Limit installer to 2 GB RAM`, etc.), no de la descarga.
- **Instalador GUI** en Escritorio falló a ~55 % con pico de 13,1 GB de RAM y `Exit 253`. La vía que funcionó: **headless silencioso** con `gamescope --backend headless` + `umu-run` (Proton Experimental) + `/VERYSILENT`, sin límite de RAM, prefijo Wine nuevo. Tardó ~5 h; el progreso real es el tamaño de `game/` (el log de Inno solo registra el wrapper inicial).
- **Diálogos atascados al final:** en headless, **QuickSFV.exe** (“Finished”) y **dxwebsetup.exe** (“Installing Microsoft DirectX”) se quedan esperando un clic invisible y bloquean el `INSTALLER_EXIT:0`. Se cierran con `xdotool` sobre el display de Xwayland del gamescope headless (`xdotool windowclose <win>`) y `kill` del `dxwebsetup.exe`; el instalador sigue y termina con `INSTALLER_EXIT:0`. Los redistributables Windows no hacen falta para PengVIn.
- **Watcher** (`watch-finalize.sh`): verifica `INSTALLER_EXIT:0`, existencia del `.exe` y `game/` > 190 GiB; solo entonces borra `parts/` y llama a `finish`.

### 2. PengVIn nativo
- **SteamOS es inmutable** (glibc 2.43): el `install.sh` con Distrobox Arch falla con `GLIBC_2.44 not found`. Compila PengVIn en **Distrobox Ubuntu 24.04** (glibc 2.39) y ejecuta el binario resultante en el host.
- Comando de build: `cargo build --release --locked -p pengvin --no-default-features --features launcher`.
- **`pengvin install --source <checkout>`** actualiza `~/.local/share/PengVIn/versions/<commit>-<build>` y el symlink `current`; el shortcut de Steam apunta a `current/pengvin`, así que sobrevive updates.
- **Driver RADV parcheado obligatorio:** sin `deps/mesa-inst` el dry-run devuelve **exit 11**. Se construye con **`pengvin setup mesa` dentro del Distrobox Ubuntu 24.04** (necesita `git`, `build-essential`, `pkg-config`, `ninja-build`, `glslang-tools`, `make`, `flex`, `bison`, headers X11/xcb/Wayland). `pengvin setup fsr4` baja las DLLs de FSR 4.
- **Bleeding edge:** `main` va por 0.3.3 con mejoras de instalador/distribución; los fixes de render recientes (incluido **hair flashes**) están en el commit de la rama inestable **`8462b442ba75`** (28 dic, 15 commits sobre el hotfix). El build bleeding usado es **`bleeding3` = `8462b442` + `e296278`** (fix de warnings/AVX-512); el instalador/distribución de `main` vive en este script/repo y en el release prebuilt. El script permite `--pengvin-ref <rama|commit>` (por defecto `main`).

### 3. Pantalla, FSR y chispas blancas
- Config recomendada en `~/.config/PengVIn/config.toml`: `upscaler="fsr4"`, `upscaler_quality="balanced"`, `ray_tracing="off"`, `frame_generation="off"`, `menu_frame_rate="30"`, `texture_detail="half"`, `small_objects="fewer"`, `precompile="all"`, `keep_free="8G"`, `swap_max="2G"`.
- **Frame Generation (`frame_generation="fsr"`)** tiene un bug documentado de **sparkles/puntos blancos brillantes** en la imagen; si aparecen, ponlo en `off`. El fix de “hair flashes” de PengVIn está en el branch inestable (ver arriba).
- **FSR 4 Model en RDNA2 (sin FP8):** `Auto` (AMD elige), `INT8 (RDNA 2)` o `Lite` si quieres más FPS; **evita `FP8`**. El log del menú muestra el modelo elegido.
- **Minimapa:** default de consola GTA VI = `Minimap (Dynamic)` con `Compass = Off`; `Minimap & Compass (Dynamic)` es opcional. PengVIn solo expone `display.minimap_zoom` (default 5).

### 4. Energía: TDP, EPP y SimpleDeckyTDP
- Plugin: **SimpleDeckyTDP** (Decky Loader; requiere `sudo` una vez para copiar a `~/homebrew/plugins` y reiniciar `plugin_loader`). Alternativa específica Legion: **LegionGo2Companion** (beta en Go S). **HHD** es más para mandos/giro/táctil; no usar dos gestores de energía a la vez.
- Perfil recomendado en SimpleDeckyTDP para Z2 Go: **TDP 33 W**, **CPU Boost ON**, **GPU BALANCE** (200–2200 MHz), **EPP performance** para compilar shaders y **EPP balance_power** para jugar (o `balance_performance` si necesitas 1 % lows).
- **Efecto medido:** con 33 W + EPP performance los 8 hilos compilaron a **4,34 GHz** (Tctl 88 °C, PPT hasta 40,7 W); antes, a 30 W con EPP balanceado, se quedaban en **~3,9 GHz** con Tctl 94–100 °C. Era límite de potencia **y** térmico a la vez. El +11 % de reloj equivale a ~10 % menos tiempo de compilación (~5 min 20 s reales); en juego GPU-bound el beneficio está sobre todo en 1 % lows.
- **Transmission** y el prefijo `~/Games/umu` no son necesarios tras instalar; se recomienda desinstalar el Flatpak y borrar restos.

### 5. Steam y arte
- Editar `shortcuts.vdf` **solo con Steam parado**. En Game Mode `steam-launcher.service` se autoarranca: el script lo enmascara (`systemctl --user mask --runtime`), lo para, edita y lo vuelve a arrancar.
- **`shortcuts.vdf` debe quedar con permisos 755**: si queda 644, Steam lo resetea a vacío (perdiendo también los shortcuts existentes).
- El appid de un shortcut no-Steam se calcula con `crc32(Exe + AppName) | 0x80000000`; aquí `4139931260` para “Grand Theft Auto VI”.
- Arte en `~/.local/share/Steam/userdata/<id>/config/grid/`: **`4139931260.png` = wide capsule 920×430**, **`4139931260p.png` = portada vertical 1200×1800**, `_hero.png` = 3840×1240, `_logo.png`, `_icon.png`. Poner una imagen vertical en `.png` la deforma en la fila de juegos recientes.
- Para una imagen arbitraria: `bash set-gtavi-grid-art.sh /ruta/imagen.jpg --apply` (wide y hero con imagen completa sobre fondo blur; portada vertical con recorte 2:3).

## Hardware de referencia

Lenovo **Legion Go S 8ARP1 (SteamOS 3.9.10)**: Ryzen Z2 Go (4C/8T, 3,0→4,3 GHz, RDNA2 12 CU, 2 MB L2 + 8 MB L3), 16 GB LPDDR5x-6400, 1 TB NVMe, pantalla 8" IPS 1920×1200 120 Hz VRR, 55,5 Wh, cargador 65 W USB-C PD 3.0, 2× USB4. Kernel 7.2.15-valve, Mesa 26.2 RADV, `amd-pstate-epp`.
