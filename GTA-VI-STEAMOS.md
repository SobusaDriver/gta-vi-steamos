# GTA VI (Xbox Series Recompile) en SteamOS — Runbook completo

> **Estado del documento:** 31 dic 2026. **Instalación completada y jugable en Legion Go S (Z2 Go)**: GTA VI descomprimido en `~/Games/GTAVI/game/` (208,8 GiB), repack borrado, PengVIn nativo con **RADV parcheado** y FSR 4, shortcut limpio en Steam, SimpleDeckyTDP instalado. Medido: warm-up de shaders ~5 min 20 s a 4,34 GHz (33 W, Tctl ~88 °C) y ~70 FPS en juego (~28–30 W). Repo: `SobusaDriver/gta-vi-steamos` (público).
>
> **Aviso legal:** este runbook asume que usas una copia de GTA VI que posees legalmente. El repack de FitGirl, Americas Launcher/ViceLauncher/PengVIn y los recompiladores son proyectos comunitarios de terceros; Rockstar no ha publicado versión PC/Linux oficial a la fecha. Úsalo bajo tu responsabilidad y la ley de tu país.

---

## Índice

1. [Resumen ejecutivo](#1-resumen-ejecutivo)
2. [Contexto y hardware](#2-contexto-y-hardware)
3. [Decisiones y por qué](#3-decisiones-y-por-qué)
4. [Requisitos](#4-requisitos)
5. [Procedimiento paso a paso](#5-procedimiento-paso-a-paso)
6. [Optimizaciones para RDNA2 / Steam Deck](#6-optimizaciones-para-rdna2--steam-deck)
7. [Integración en SteamOS y Decky](#7-integración-en-steamos-y-decky)
8. [Troubleshooting](#8-troubleshooting)
9. [Estado actual y pendientes](#9-estado-actual-y-pendientes)
10. [Fuentes y enlaces](#10-fuentes-y-enlaces)
11. [Actualización 31 dic 2026: cierre, bleeding edge y aprendizajes](#11-actualización-31-dic-2026-cierre-bleeding-edge-y-aprendizajes)

---

## 1. Resumen ejecutivo

**Objetivo:** jugar GTA VI (dump Xbox Series v1.0.2.1 + recompilación comunitaria) en la Steam Deck con el menor número de capas posible:

- **Runtime nativo Linux**: **PengVIn 0.3.3 hotfix** (Rust → Vulkan/RADV, sin Wine ni Proton).
- **Repack**: FitGirl #7381 (`GTA VI v1.0.2.1 Xbox Series Recompile + Americas Launcher`), 147,4 GB comprimido, 208,8 GB instalado. El repack es **temporal**: se borra tras instalar.
- **Descarga**: Transmission 4.1.5 Flatpak, daemon headless con CLI (`transmission-remote`) y WebUI local.
- **Toolchain de compilación**: Rustup y Radicle en `$HOME`; `install.sh` oficial de PengVIn compila dentro de un Distrobox rootless `pengvin` (Arch) porque SteamOS es inmutable. El binario resultante es un ELF nativo que corre directo sobre SteamOS.
- **Integración**: shortcut en Steam + artwork con Decky/SteamGridDB; Decky actualizado a v4.0.0.

**Resultado buscado:** un binario nativo `~/.local/share/PengVIn/current/pengvin`, el juego en `~/Games/GTAVI/game/`, lanzado desde Game Mode con preset Handheld/Series S, FSR 4 y ajustes de rendimiento para la APU Z2 Go (RDNA2).

### Estado al redactar

| Bloque | Estado |
|---|---|
| Espacio liberado | ✅ De 336 GB a **395–396 GB libres** (se borraron 61 GB de juegos) |
| Transmission | ✅ 4.1.5 instalado, daemon activo (`systemd --user`), configurado, RPC probado |
| Descarga | ✅ **100 %** (158,3 GB / 147,4 GiB), torrent en seeding (pausar seeding durante la instalación); `parts/` contiene `fg-01..06.bin` + `setup.exe` |
| Decky | ✅ Actualizado a **v4.0.0** (servicio activo); falta confirmar UI tras reiniciar Steam |
| Radicle + Rustup | ✅ En `$HOME`; seed oficial caído → fallback HTTPS firmado de oak |
| Fuente PengVIn | ✅ Clonada en `~/Games/GTAVI/PengVIn`, HEAD `868b0c824a88` |
| Build PengVIn | ✅ Rebuild en Ubuntu 24.04 (`pengvin-u24`, glibc 2.39) terminó (`Finished release ... 15m 25s`, `U24_BUILD_OK`); `pengvin 0.3.3` verificado en host, `current` apunta a la versión nueva; contenedores/artefactos borrados |
| Config + FSR 4 | ✅ `--stage optimize` aplicado: `~/.config/PengVIn/config.toml` válido (`dry-run`: exit 13 por falta de juego, sin error de config) y DLLs FSR 4/FG en `~/.local/share/PengVIn/deps/fsr4` |
| Script | ✅ `gta-vi-steamos-setup.sh` + este doc, versionados en repo GitHub público `SobusaDriver/gta-vi-steamos` |
| Instalar repack | ⏳ Pendiente al 100 % de descarga |
| Config PengVIn + optimizaciones | ⏳ Pendiente (sección 6) |

---

## 2. Contexto y hardware

### 2.1 La máquina

| Dato | Valor |
|---|---|
| Host | `steamdeck.local` / `192.168.18.26` (usuario `deck`, SSH por clave) |
| Equipo | **Lenovo Legion Go S 8ARP1 (SteamOS)** — pantalla 8" IPS WUXGA 1920x1200 120 Hz VRR, 500 nits, táctil; batería 55,5 Wh; cargador **65 W USB-C PD 3.0**; **2x USB4 40 Gbps** (PD 3.0 + DP 1.4); microSD; 3,5 mm; Wi-Fi 6E RZ616; ~730 g |
| SO | SteamOS 3.9.10, build `20261217.1`, glibc **2.43** |
| Kernel | `7.2.15-valve-stable3.9-3-1-neptune-72-g113d0e79f3b2` |
| CPU | AMD **Ryzen Z2 Go** (4 núcleos / 8 hilos, 3,0 GHz base → **4,3 GHz** max PSREF; observado 4,37 GHz; 2 MB L2 + 8 MB L3; **AVX2** ✓) |
| GPU | RDNA2 integrada — `AMD Ryzen Z2 Go (RADV REMBRANDT)` |
| Vulkan | 1.4.350, Mesa **26.2.0-devel** (`vulkan-radeon`), `mesa` 26.1.2 |
| RAM | 16 GB LPDDR5x-6400 soldados (14 GiB visibles) + zram 7,5 G |
| TDP / modos | Legion Go S: Quiet 10 W, Balance 15 W, Performance 30 W, **Custom 5–40 W** (Quick Access + Y en Game Mode; TDP Limit en el menú de rendimiento) |
| Disco | 1 TB M.2 2242 PCIe 4.0 x4 (941 GiB visibles; `/home` en nvme0n1p8) |
| Red | Wi-Fi 5 GHz 160 MHz (“LALLEMAND 5G”), enlace 1921 Mbit/s, -40 dBm; internet picos ~900 Mbps |
| Preinstalado por Valve | `distrobox`, `podman`, `flatpak`, `git`, `glslangValidator`, `unrar`, `7z`, `umu`, `proton-fsr4-lite`, Decky plugins |
| Decky | v4.0.0 (antes v3.3.1), servicio de sistema `plugin_loader.service` |

### 2.2 Estado de espacio (histórico)

- Inicio: **336 GB libres**.
- Auditoría: Steam 407 GB (`RDR2` 120, `God of War` 65, `Cyberpunk 2077` 63, `Detroit` 60, `MH Rise` 35, `Helldivers 2` 24…); Heroic/E epic 139 GB (`Control` 43, `A Plague Tale` 42, `Sker Ritual` 21, `Callisto Protocol` 19…); `compatdata` 8,4 GB; `shadercache` 7,2 GB; `.cache` 197 MB.
- Se borraron:
  - `A Plague Tale: Innocence` (42 GB) desde Heroic → **378 GB**.
  - `The Callisto Protocol` (19 GB): carpeta huérfana sin ejecutable, no listada en Heroic → **396 GB**.
- `flatpak update --user` (Heroic + runtimes) dejó **395 GB**.
- Con descarga + build en marcha: **232 GiB libres** al último corte (681 GiB usados): `parts/` ya reserva 148 GiB (descarga al 25,9 %), `pv-u24` 4,7 GiB, `PengVIn/staging` 5,5 GiB, `containers` 492 MiB, `.var/app` 981 MiB.

**Cálculo del pico:** 147,4 GiB de repack + 208,8 GiB instalados ≈ **356 GiB en el pico de instalación**. Con ~395 GiB libres tras borrar juegos quedaban ~39 GiB de margen; al limpiar artefactos de compilación (~15 GiB) y partir de ~246 GiB libres, quedarán **~37 GiB** durante la instalación y **~185 GiB** tras borrar `parts/`.

**Tamaños finales:** juego instalado **208,8 GiB** (~224 GB decimales) + PengVIn **~398 MiB** (1 versión, binario 417.307.896 B) + FSR4/FG **~70 MiB** + config ≈ **209,3 GiB**; aparte, la caché de shaders (`~/.cache/PengVIn`, tope 16 GiB por defecto) y saves.

---

## 3. Decisiones y por qué

### 3.1 Runtime: PengVIn (vs ViceLauncher / AmericasLauncher)

| | **PengVIn 0.3.3** | ViceLauncher 3.0.8 | AmericasLauncher 3.3.x/3.6.8 |
|---|---|---|---|
| Qué es | Runtime nativo Linux (ELF Rust → Vulkan/RADV) | Manager AppImage/Windows que lanza **runners Windows** bajo **Proton** | Manager Windows (.NET 8); fork Linux separado (`isaac-btw/AmericasLauncher-linux`) |
| Capas en Deck | **Cero Wine/Proton** | Manager + Proton + VKD3D | Manager + Proton (runners recomendados AMD: Larpcity, Larp-AMD, ReVIctory) |
| CLI | `pengvin run/install/--dry-run/...` | AppImage GUI | GUI |
| Evidencia en Deck | Reddit r/GTA6PCRecomp: Steam Deck OLED, 24 tests **~10–11 fps base, ~20–22 con FG 2×** | Sin mediciones públicas en Deck | Sin mediciones en Deck |
| Fuente | Radicle firmado `rad:z2K8...` | GitHub | GitHub (Win) + fork Linux |
| Uso en este plan | **Runtime principal** | Alternativa de conveniencia | Solo si se quiere probar otros runners |

**Conclusión:** PengVIn es el único que ejecuta el dump Xbox directamente en Linux sobre RADV. En una APU con 16 GB compartidos ahorra toda la capa Wine/VKD3D. La carpeta `game/` del repack no se toca: cualquier launcher alternativo puede usarla después, y ViceLauncher/AmericasLauncher sirven de red de seguridad.

### 3.2 Cliente torrent: Transmission (vs qBittorrent)

- **Transmission 4.1.5 Flatpak** trae `transmission-daemon`, `transmission-remote`, `transmission-cli`, `transmission-show`.
- **qBittorrent** tiene mejor motor (libtorrent) y GUI, pero **no tiene CLI oficial completa** (solo `qbittorrent-nox` + WebUI/API), y su Flatpak solo empaqueta la GUI; `qbittorrent-nox` existe en el repo de SteamOS pero requiere pacman/root y se pierde en updates del OS.
- Para **un solo torrent de 158 GB, controlado por SSH**, Transmission es más simple, ligero y persistente en `$HOME`. La WebUI se abre desde Firefox en modo Escritorio o por túnel SSH.

### 3.3 Todo en espacio de usuario (no tocar el sistema inmutable)

- SteamOS tiene `/` inmutable: `pacman -S …` y `/etc` se pierden o rompen tras actualizaciones.
- Estrategia:
  - **Flatpak** para apps (Transmission) → `~/.local/share/flatpak` + `~/.var/app`.
  - **Rustup y Radicle** → `~/.cargo`, `~/.rustup`, `~/.radicle`.
  - **Compilación de PengVIn** → Distrobox rootless `pengvin` (podman), que SteamOS trae de fábrica; el propio `install.sh` de PengVIn lo impone en SteamOS (`box_needed()` detecta `ID=steamos`).
  - **Nada de `sudo`** en nuestro trabajo. El único uso de `sudo` fue manual del usuario para instalar Decky v4.0.0.
- Alternativas para tener `gcc/rust/cmake` sin tocar root:
  1. **Distrobox** (actual, oficial de PengVIn en SteamOS).
  2. **Flatpak SDK** (`org.freedesktop.Sdk` / `org.gnome.Sdk` + extensión Rust): 100 % usuario, pero sandbox y rutas más incómodas.
  3. Toolchains en `~/opt` (rustup ya; cmake/ninja estáticos; gcc+sysroot o micromamba/conda-forge): más frágil.
- Clave: el contenedor es **solo compilador**; el binario final corre nativo y el contenedor puede borrarse (`distrobox rm -f pengvin`).

### 3.4 Radicle: por qué y el rodeo del seed caído

- PengVIn se distribuye por **Radicle firmado**: repo `rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b`, delegado `did:key:z6MkkqggdCL9gzKmDcrEYVjT4NW5TbB8E6jmkrnW34sj9oih`, HEAD main `868b0c824a88fde6517187d9b02a0397a2e3ffbc` (0.3.3 hotfix, 26 dic 2026).
- El seed de PengVIn (`z6MkoD4t…` → `hkm0b4ywrts.sn.mynetname.net:8776`) estaba caído/rechazando conexiones el 30 dic.
- `install.sh` incluye un **fallback HTTPS firmado**: intenta `sync` por Radicle, y si falla descarga refs firmadas desde `iris.radicle.network`, `seed.radicle.garden` o `seed.pipapo.org` (los dos primeros redirigen a **`oak.radicle.garden`**), verifica la firma del delegado con `openssl pkeyutl -verify` y compara `refs/rad/sigrefs` contra los refs reales.
- El clone directo del código también funciona por Git HTTPS: `https://oak.radicle.garden/rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b.git` (mismo commit `868b0c824a88`).

### 3.5 Por qué el repack no se queda

- El torrent descarga partes `.rar` comprimidas (147,4 GiB). El instalador las descomprime a `game/` (208,8 GiB).
- Mientras se instala, **conviven** → pico de ~356 GB.
- Tras verificar la integridad: se borran las partes y temporales; solo queda `game/`. El repack se puede volver a descargar si hiciera falta.
- `setup-alt.exe` existe como instalador alternativo que usa la carpeta destino para temporales (evita llenar `C:` del prefijo).

---

## 4. Requisitos

### 4.1 Hardware / SO

- x86-64 con AVX2; GPU AMD **RDNA 2/3/4** (RDNA2 es soportada; PengVIn está más afinado para RDNA4, de ahí las expectativas moderadas).
- Vulkan RADV + Mesa reciente (SteamOS 3.9.10 con Mesa 26.2 los trae).
- glibc ≥ 2.39 (tenemos 2.43).
- 16 GB de RAM compartida: es el principal cuello de botella junto a la CPU de 4 núcleos.
- ~**400 GB libres** antes de descargar para cubrir el pico; o PC externo para instalar y copiar solo `game/` (208,8 GB).

### 4.2 Software

- Herramientas ya en SteamOS: `git`, `flatpak`, `distrobox`, `podman`, `glslangValidator`, `unrar`, `7z`, `umu`, `proton-fsr4-lite`.
- Instalado por nosotros en `$HOME`: Rustup (`~/.cargo`), Radicle (`~/.radicle`), Transmission Flatpak, aria2 fallido (no se instaló).
- Cuentas/acceso: SSH `deck@steamdeck.local` (clave), Deck en la misma red; si está dormida, despertarla.
- Opcional: Decky Loader + plugin SteamGridDB (ya presentes) para artwork; Firefox para WebUI.

### 4.3 Red

- Línea de ~900 Mbps de pico → teórico 112,5 MB/s; práctico ~90–105 MB/s en descarga directa.
- BitTorrent observado en Deck: 3 → 19 MB/s según peers (~150 Mbps = ~17 % del enlace). Se subieron límites a 200 peers/torrent y 500 globales. El puerto 51413 no estaba reenviado; el ETA real está dominado por el swarm.
- Nota 900 “megas”: son **Mbps**, no MB/s (dividir entre 8).

### 4.4 Legal

Solo para copias propias legales. Este documento no incluye binarios del juego.

---

## 5. Procedimiento paso a paso

> Todos los comandos desde SSH salvo que diga otra cosa. En **jobs largos** usar `systemd-run --user --unit=… --collect` porque SteamOS mata procesos de la sesión SSH al desconectarse (incluso con `nohup`).

### Fase 0 — Preparación: auditoría, espacio y backups

```bash
ssh deck@steamdeck.local

# Estado y candidatos a borrar
df -h /home
du -sh ~/Games/Heroic/*/ | sort -rh
du -sh ~/.local/share/Steam/steamapps/common/*/ | sort -rh
du -sh ~/.local/share/Steam/steamapps/{shadercache,compatdata}
du -sh ~/.cache ~/.local/share/Trash

# Estructura de trabajo y backup de accesos directos
mkdir -p ~/Games/GTAVI/{parts,logs,scripts}
cp -n ~/.local/share/Steam/userdata/*/config/shortcuts.vdf ~/Games/GTAVI/shortcuts.vdf.bak
```

- Se desinstaló desde Heroic `A Plague Tale` (42 GB).
- `TheCallistoProtocol` era una carpeta huérfana de 19 GB (sin `.exe`, no registrada en Heroic) → se borró con `rm -rf ~/Games/Heroic/TheCallistoProtocol`. Los `Prefixes/` no se tocaron.
- Resultado: **396 GB libres** antes de descargar.

### Fase 1 — Transmission Flatpak (descarga)

```bash
flatpak install --user -y flathub com.transmissionbt.Transmission
```

Configuración creada en `~/.config/transmission-daemon/settings.json` (generada desde `--dump-settings` y editada):

- `download_dir`: `/home/deck/Games/GTAVI/parts`
- `rpc_enabled: true`, `rpc_port: 9091`, `rpc_bind_address: 127.0.0.1`, sin auth, whitelist 127.0.0.1/::1
- `incomplete_dir_enabled: false`, `lpd_enabled: false`, `dht_enabled: true`, `pex_enabled: true`, `start_added_torrents: true`, `cache_size_mib: 256`
- `peer_limit_per_torrent` se subió luego de 50 → **200**; `peer_limit_global` 200 → **500**.

Servicio `~/.config/systemd/user/transmission-daemon.service`:

```ini
[Unit]
Description=Transmission daemon (Flatpak)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/bin/flatpak run --command=transmission-daemon com.transmissionbt.Transmission --foreground --config-dir /home/deck/.config/transmission-daemon --download-dir /home/deck/Games/GTAVI/parts
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
```

```bash
systemctl --user daemon-reload
systemctl --user enable --now transmission-daemon.service

# Probar
flatpak run --command=transmission-remote com.transmissionbt.Transmission 127.0.0.1:9091 -si
flatpak run --command=transmission-remote com.transmissionbt.Transmission 127.0.0.1:9091 -l
```

**Añadir el magnet (obligatorio entre comillas en CLI por `&` y `?`; en WebUI sin comillas):**

```bash
ssh deck@steamdeck.local 'flatpak run --command=transmission-remote com.transmissionbt.Transmission 127.0.0.1:9091 -a "magnet:?xt=urn:btih:00D4FB6A08723291E813E590AF693EA10214E3ED&dn=…"'
```

**Ver progreso:**
- CLI: `-l` (tabla), `-t 1 -i` (detalle: 158,3 GB, 37 738 piezas de 4 MiB).
- WebUI: túnel `ssh -N -L 9091:127.0.0.1:9091 deck@steamdeck.local` y abrir `http://127.0.0.1:9091/transmission/web/`; o en la Deck, Firefox en modo Escritorio a esa URL.
- Game Mode no tiene indicador nativo; opción futura: shortcut no-Steam con Firefox kiosko.

**Pausar/reanudar:** `… -t all -S` / `… -t all -s`.

### Fase 2 — Radicle + Rustup (dependencias de PengVIn)

```bash
curl -sSfL https://radicle.dev/install | sh   # instala en ~/.radicle/bin
export PATH="$HOME/.radicle/bin:$PATH"
rad auth --alias steamdeck                    # identidad
rad node start

# Rust
curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable
```

Config útil de Radicle (`~/.radicle/config.json`) — el puerto correcto del seed es **8776**, no 8777:

```json
"preferredSeeds": ["z6MkoD4tKh4U8QKLQi5c91QMrAPJNVKsXEmfXEWHnZN5YenP@hkm0b4ywrts.sn.mynetname.net:8776"],
"node": { "connect": ["z6MkoD4tKh4U8QKLQi5c91QMrAPJNVKsXEmfXEWHnZN5YenP@hkm0b4ywrts.sn.mynetname.net:8776"] }
```

El seed estaba caído el 30 dic (connection refused; también `seed.pengvin.dev` sin DNS). No bloquea: `install.sh` tiene fallback firmado HTTPS. Para comprobar antes de instalar:

```bash
git ls-remote https://oak.radicle.garden/rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b.git HEAD
# 868b0c824a88fde6517187d9b02a0397a2e3ffbc
```

### Fase 3 — PengVIn: fuente, compilación y verificación

```bash
cd ~/Games/GTAVI
git clone https://oak.radicle.garden/rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b.git PengVIn
cd PengVIn
git rev-parse HEAD        # debe ser 868b0c824a88fde6517187d9b02a0397a2e3ffbc
chmod +x install.sh

# Build en segundo plano (sobrevive a desconexiones SSH)
systemd-run --user --unit=gtavi-pengvin-install --collect bash -c \
  'cd ~/Games/GTAVI/PengVIn && ./install.sh --update --installer > ~/Games/GTAVI/logs/pengvin-install.log 2>&1; echo EXIT:$? >> ~/Games/GTAVI/logs/pengvin-install.log'
```

**Qué hace `install.sh --update --installer`:**
1. Detecta SteamOS → crea Distrobox `pengvin` con `docker.io/library/archlinux:latest` (rootless podman).
2. Instala dentro del box: `base-devel git python python-numpy rustup glslang ninja cmake unzip 7zip vulkan-headers vulkan-icd-loader libxcb libx11 libxshmfence libxrandr wayland libpipewire libxcursor libxi libxss libxkbcommon-x11 fontconfig alsa-lib libpulse mesa`.
3. `sync_installer`: intenta Radicle y si falla hace fetch HTTPS firmado (`iris.radicle.network` / `seed.radicle.garden` → redirigen a oak); verifica firma y refs.
4. Compila: `cargo build --release --locked -p pengvin` (con `--jobs` limitado por RAM disponible).
5. Instala en `~/.local/share/PengVIn/` (`current/pengvin` + menú de aplicaciones `pengvin.desktop`).

**Monitoreo del build:**
```bash
systemctl --user is-active gtavi-pengvin-install
tr '\r' '\n' < ~/Games/GTAVI/logs/pengvin-install.log | grep '==>' | tail -5
tr '\r' '\n' < ~/Games/GTAVI/logs/pengvin-install.log | tail -15
```

**Al terminar:**
```bash
~/.local/share/PengVIn/current/pengvin --version
# Si OK y quieres cero contenedor:
distrobox rm -f pengvin
# (los updates vía install.sh recrearán el box automáticamente)
```

> **Gotcha de glibc (30 dic 2026):** el build en `archlinux:latest` terminó bien (`EXIT:0`, 12m30s) pero enlazó contra **glibc 2.44**; SteamOS 3.9.10 tiene **2.43** → `GLIBC_2.44 not found` al ejecutar en host. Fix: crear `pengvin-u24` con `ubuntu:24.04` (glibc 2.39), instalar `build-essential git python3 python3-numpy glslang-tools ninja-build cmake unzip p7zip-full pkg-config libvulkan-dev libwayland-dev libxkbcommon-dev libxkbcommon-x11-dev libxcb1-dev libx11-dev libxshmfence-dev libxrandr-dev libxcursor-dev libxi-dev libxss-dev libasound2-dev libpulse-dev libpipewire-0.3-dev libfontconfig1-dev libudev-dev libdrm-dev`, rustup 1.100.1 en `$HOME/.local/share/pv-u24/{cargo,rustup}` y compilar con `CARGO_TARGET_DIR=$HOME/.local/share/pv-u24/target cargo build --release --locked -p pengvin --no-default-features --features launcher`. El binario resultante funciona en SteamOS y se instala con `pengvin install --source ~/Games/GTAVI/PengVIn` (sin `--staged`: con `--staged` copia la versión pero no actualiza el symlink `current`; verificado el 30 dic).
> No borrar `~/.local/share/PengVIn/` ni el repo `~/Games/GTAVI/PengVIn`.

### Fase 4 — Instalar el repack (pendiente: al 100 % de descarga)

1. Verificar `-l` al 100 % y que no haya errores de hash.
2. Instalar **en la Deck** con instalador FitGirl (`setup.exe`; `setup-alt.exe`/variante alt si hay problemas de espacio temporal) bajo **umu + Proton Experimental** en un prefijo desechable. Helper incluido (ejecutar en Konsole dentro de Modo Escritorio):
   ```bash
   bash ~/Games/GTAVI/scripts/launch-repack-installer.sh
   ```
   Elige destino `Z:\\home\\deck\\Games\\GTAVI`. Si corre en silencio (`install-repack-silent.sh`) no hay ventana: ver progreso con `progress.sh` (sección 5.7). Detalles:
   - Carpeta destino: `~/Games/GTAVI/` → debe quedar `~/Games/GTAVI/game/game_scarlett_master.exe`.
   - `setup.exe`/`setup-alt.exe` pide ≥8 GB libres de RAM; en Deck esperar **3–5 h**.
   - Alternativa: instalar en un PC Windows/Linux y copiar solo `~/Games/GTAVI/game/` (208,8 GB) por `rsync`.
3. Pasar el **integrity check** del instalador.
4. Confirmar:
   ```bash
   ls -la ~/Games/GTAVI/game/game_scarlett_master.exe
   du -sh ~/Games/GTAVI/game
   ```
5. **Borrar el repack y temporales**:
   ```bash
   rm -rf ~/Games/GTAVI/parts/*
   rm -rf ~/Games/GTAVI/prefix-installer   # si se usó un prefijo desechable
   df -h /home
   ```
   Queda solo el juego instalado (~208,8 GB).

### Fase 5 — Primera ejecución de PengVIn

```bash
# Dependencia opcional recomendada: FSR 4 (DLLs de AMD para PengVIn; FSR 4 necesita RDNA 2+)
~/.local/share/PengVIn/current/pengvin setup fsr4

# Ver settings resueltos y luego ejecutar apuntando a game/
~/.local/share/PengVIn/current/pengvin run --game ~/Games/GTAVI/game --dry-run
~/.local/share/PengVIn/current/pengvin run --game ~/Games/GTAVI/game
```

- Primer arranque: **warm-up/precompilación de shaders** (`run.precompile = "all"`, default) puede tardar **10+ min** en la Z2 Go; no matar el proceso.
- El `--game` también se puede fijar en `~/.config/PengVIn/config.toml` (clave `game = "..."`) o desde el menú del launcher.
- Añadir/verificar el acceso directo en Steam que crea el instalador (`.desktop` / shortcut PengVIn); si no existe, crearlo apuntando al binario y carpeta de trabajo `~/Games/GTAVI/game`.

### Fase 6 — Script de automatización incluido

`gta-vi-steamos-setup.sh` (en la raíz del repo) reproduce todo el proceso. Se ejecuta **en la Deck** como usuario `deck` (sin sudo):

```bash
# desde la Mac: copiar y ejecutar por SSH
scp gta-vi-steamos-setup.sh deck@steamdeck.local:~/Games/GTAVI/scripts/
ssh deck@steamdeck.local 'bash ~/Games/GTAVI/scripts/gta-vi-steamos-setup.sh --stage all --wait-download'

# o stages por separado
bash gta-vi-steamos-setup.sh --stage prep
bash gta-vi-steamos-setup.sh --stage torrent          # instala Transmission, escribe config y añade el magnet
bash gta-vi-steamos-setup.sh --stage torrent --wait-download
bash gta-vi-steamos-setup.sh --stage pengvin          # clona fuente, compila en Ubuntu 24.04, instala y borra contenedores
bash gta-vi-steamos-setup.sh --stage optimize         # escribe ~/.config/PengVIn/config.toml + descarga FSR 4
bash gta-vi-steamos-setup.sh --stage finish --clean-repack
```

- **Magnet incluido** en la variable `MAGNET` (hash `00d4fb…`). El script evita duplicar el torrent si ya está añadido.
- Flags: `--stage`, `--wait-download`, `--clean-repack`, `--keep-boxes`, `--force`, `--force-build`, `--min-free-gb N`.
- **Bundle prebuilt:** `--stage pengvin` comprueba primero si `~/.local/share/PengVIn/current/pengvin` ya tiene el SHA-256 del release (`d5bd76…`), o si existe el asset en `~/Games/GTAVI/` / `~/Games/GTAVI/releases/` / `$PENGVIN_PREBUILT`, o si `gh` autenticado puede descargarlo del release público. Solo compila en local si no encuentra el bundle (o con `--force-build`).
- `--stage all` = prep → torrent → pengvin → optimize → finish. El paso de `finish` espera a que instales el repack con el GUI (setup-alt.exe); si falta `game/game_scarlett_master.exe`, imprime las instrucciones y sale sin error.
- El build usa el contenedor `pengvin-u24` (Ubuntu 24.04, glibc 2.39) para que el binario corra en SteamOS 2.43; al terminar borra `pengvin-u24`, el antiguo `pengvin` y los artefactos de compilación (`~/.local/share/pv-u24`, `~/.local/share/PengVIn/staging`, `~/.local/share/PengVIn/src`, ~10 GB) — salvo `--keep-boxes`.

#### Presupuesto de espacio (importante)

- Transmission, con `preallocation` activo, **reserva los 148 GiB del repack al empezar** (ficheros `.part` de 73+48+21 GiB): por eso el espacio libre cae de ~396 GiB a ~232 GiB aunque el progreso sea 25 %; no baja más durante la descarga.
- Con free ~232 GiB: quitando artefactos de build (~10 GB) quedan ~242 GiB.
- Instalado el juego (208,8 GiB): quedan **~33 GiB** de margen durante la instalación (suficiente pero justo; cerrar apps y usar `setup-alt.exe`).
- Tras borrar el repack (148 GiB) quedan **~180 GiB** libres.

---

## 6. Optimizaciones para RDNA2 / Steam Deck

> Estado: **aplicada** por `--stage optimize` (30 dic). `pengvin run --dry-run` resolvió las claves y solo devolvió exit 13 (falta el juego); no hubo error de config. FSR 4/FG descargados en `~/.local/share/PengVIn/deps/fsr4`. Todo es reversible desde `~/.config/PengVIn/config.toml` o el menú PengVIn en pausa.

Config base: copiar `config.example.toml` del repo a `~/.config/PengVIn/config.toml` y descomentar solo lo elegido. Claves y valores soportados vistos en `apps/pengvin/src/settings.rs`, `config.example.toml` y `crates/pengvin-game/src/graphics_settings.rs`:

| Clave | Valor propuesto | Por qué |
|---|---|---|
| `title.console` | `series-s` | Menos presupuesto de memoria que Series X; ideal con VRAM/RAM compartida de 16 GB (serde kebab-case) |
| `graphics.preset` | `handheld` | Preset por defecto para APU de handheld: “Series S, con menos que ninguna consola dibuja” |
| `display.upscaler` | `fsr4` | FSR 4 en RDNA2+; instalar DLLs con `pengvin setup fsr4` |
| `display.upscaler_quality` | `balanced` o `quality` | En 800p, `performance` rinde más pero emborrona; probar en juego |
| `display.ray_tracing` | `off` | En PengVIn `off` = “Minimal” (deja fuera casi todo el RT, lo más caro en RDNA2); puede oscurecer interiores |
| `display.frame_generation` | `fsr` (2×) opcional | Sube FPS percibidos (~20–22 en Deck OLED según tests); más latencia; probar |
| `display.menu_frame_rate` | `30` | Ahorra batería en mapa/pausa |
| `display.texture_detail` | `half` | Menos VRAM/ancho de banda en texturas (opcional) |
| `display.small_objects` | `fewer` / `fewest` | Menos objetos pequeños |
| `display.depth_of_field` | `false` | Ahorra postproceso |
| `display.heat_haze` | `false` | Ahorra shader de distorsión |
| `display.fog_smoothing` | `filter` (default) | Evitar `full` (más lento) |
| `display.vignette` | `false` | Menos postproceso (opcional) |
| `display.fast_shaders` | `auto` | Reemplazos seguros por defecto; `true` usa todos los compatibles (puede añadir glitches) |
| `title.fast_simulation` | `true` | Más FPS en calles llenas (LOD de tráfico/peatones) |
| `title.fast_lighting` | `true` | Menos precisión en iluminación indirecta/sombras lejanas a cambio de FPS |
| `title.skip_press_play` | `true` | Arranca automático al enfocar la ventana |
| `title.splash` | `false` | Salta splash de PengVIn |
| `run.precompile` | `all` (default) | Precompila shaders antes de jugar |
| `run.warm_objects` | `true` (default) | Carga objetos de shader cacheados al inicio |
| `run.keep_free` | `8G` (default) | RAM de reserva para el sistema; no bajar mucho en APU |
| `run.swap_max` | `2G` (default) | Límite de swap con zram |
| `driver.vulkan` | `auto` | Usa RADV en AMD; `radv` es el driver RADV parcheado si se instala/usará |

**Prohibido/con cuidado:**
- `neural_rendering`/DLSSNR-AMD es solo RDNA 4 (RX 9000); no aplica a Z2 Go.
- DLSS/XeSS requieren componentes externos; no aportan sobre AMD salvo pruebas.
- No desactivar `precompile` en el primer arranque (empeora stutters).
- No tocar root ni variables `amdgpu.*` por kernel; SteamOS ya gestiona TDP/GPU.
- En Steam Deck, ajustar TDP/FPG desde el menú de rendimiento de SteamOS (p. ej. 15 W portátil) y limitar el FPS con el frame limiter de PengVIn (`display.frame_interval`) o MangoHud.

**Portátil vs dock:** misma config base; en dock, subir `display.output`/resolución y bajar calidad (FSR a `performance`) desde el menú PengVIn. Si se quiere automatizar, un wrapper de lanzamiento puede detectar el monitor activo; no imprescindible.

**Extra recomendable:** comprobar en el juego (pestaña PengVIn del menú de pausa) los valores reales y usar F3 para el HUD de rendimiento; `Shift+F3` guarda 30 s de historial si se activa `run.performance_history`.

---

## 7. Integración en SteamOS y Decky

- **Decky Loader:** se actualizó a **v4.0.0** con el instalador oficial (requirió `sudo`; en Deck se ejecutó con `chmod +x /tmp/decky-install.sh && sudo /tmp/decky-install.sh`). Plugins presentes: `Mako`, `decky-autoflatpaks`, `decky-steamgriddb` (son root, se actualizan luego desde QAM → Decky).
- Tras actualizar: **Steam → Alimentación → Reiniciar Steam** para que Decky v4 vuelva a montar el frontend en el QAM (la v3.3.1 no montaba con el Steam actual; por eso no aparecía el enchufe).
- **Shortcut del juego:** PengVIn instala `pengvin.desktop` y puede crear el shortcut de Steam; verificar en Game Mode. Si se crea a mano: Aplicación no-Steam → destino `~/.local/share/PengVIn/current/pengvin`, argumentos `run --game /home/deck/Games/GTAVI/game`, “Iniciar en” `~/Games/GTAVI/game`.
- **Artwork:** SteamGridDB plugin para portada/hero/logo.
- **Backups:** `~/Games/GTAVI/shortcuts.vdf.bak` guardado antes de tocar shortcuts.
- **Flatpak pendiente de sistema** (Firefox 162.0 etc.) y update de SteamOS requieren `sudo` (no ejecutados por quien escribe).

---

## 8. Troubleshooting

| Síntoma | Causa | Solución |
|---|---|---|
| `ssh steamdeck.local` no resuelve y ping a 192.168.18.26 falla | Deck suspendida / WiFi caído | Despertar; en Steam → Configuración → Energía → suspensión automática: nunca mientras se descarga/compila |
| `rad clone` falla “Could not connect. No addresses known” | Seed oficial caído o puerto incorrecto | Usar puerto **8776** y host `hkm0b4ywrts.sn.mynetname.net`; si sigue caído, usar fallback HTTPS de `install.sh` o `git clone https://oak.radicle.garden/rad:z2K8…git` verificando HEAD `868b0c824a88` |
| `nohup …` o comandos SSH largos mueren solos | SteamOS mata la sesión al cerrar SSH | `systemd-run --user --unit=… --collect bash -c '…'` y revisar `journalctl --user -u …` / log en `~/Games/GTAVI/logs` |
| `sudo: /tmp/decky-install.sh: command not found` | `curl` deja el script sin `+x` y el script se re-ejecuta con `sudo "$0"` | `chmod +x /tmp/decky-install.sh && sudo /tmp/decky-install.sh` |
| Decky no aparece en QAM | Frontend no montado sobre el Steam nuevo | Decky ≥ v4.0.0, reiniciar Steam; en Escritorio no aparece (solo Game Mode) |
| Torrent lento | Peers limitados / puerto 51413 sin forward | Subir peer limit (ya 200/500); reenviar TCP/UDP 51413 a 192.168.18.26 si se puede; IPv6 nativa puede servir sin NAT |
| Build muy lento en Deck | 4 núcleos Zen2 + Rust release + shaders | Normal: 15–40 min; no está colgado si `systemctl --user is-active gtavi-pengvin-install` dice `active` y el log compila crates |
| `pengvin: /usr/lib/libm.so.6: version GLIBC_2.44 not found` | `install.sh` compiló dentro de Arch (`archlinux:latest`, glibc 2.44) y SteamOS tiene glibc 2.43 | Recompilar en un contenedor con glibc ≤ 2.43 y ≥ 2.39: **Ubuntu 24.04** (`pengvin-u24`, glibc 2.39) con `cargo build --release --locked -p pengvin --no-default-features --features launcher`; verificar `--version` en el host antes de instalar |
| Instalador crashea por RAM | 16 GB compartidos | Cerrar todo, usar `setup-alt.exe`, no jugar durante la instalación |
| FSR 4 no disponible | Faltan DLLs de AMD | `pengvin setup fsr4` |
| Frames muy bajos | RT activo, preset Series X | `title.console=series_s`, `graphics.preset=handheld`, `display.ray_tracing=off`, FSR `balanced/performance` |

**Notas de seguridad:**
- No ejecutar binarios “PengVIn para Windows” de mirrors no oficiales: el proyecto es solo Linux y se distribuye firmado por Radicle.
- El `install.sh` verifica la firma del delegado; el clone Git directo se valida por el hash de commit publicado (`868b0c824a88`).
- El RPC de Transmission está solo en `127.0.0.1:9091`, sin auth: no exponerlo a la LAN.

---

## 9. Estado actual y pendientes

### Hecho ✅
- Auditoría de almacenamiento y liberación de 61 GB (`APlagueTale`, `TheCallistoProtocol`).
- Transmission 4.1.5 Flatpak + daemon `systemd --user` + tunel/WebUI/CLI; peer limits subidos; magnet añadido (hash `00d4fb…`).
- Flatpak de usuario actualizado; requisito `jq` verificado.
- Decky actualizado a **v4.0.0**, `plugin_loader` activo/enabled.
- Radicle 1.11.0 y Rustup/cargo 1.101 en `$HOME`.
- Repo PengVIn clonado por HTTPS de oak (HEAD `868b0c824a88`).
- `install.sh --update --installer` terminó (`EXIT:0`, 12m30s) pero su binario Arch falló en host por **GLIBC_2.44**; documentado y resuelto con rebuild Ubuntu 24.04.
- Rebuild `pengvin-u24`: `Finished release profile in 15m 25s`, `pengvin 0.3.3` verificado en host.
- `pengvin install --source ~/Games/GTAVI/PengVIn` (sin `--staged`, que no actualiza el symlink `current`) → `current` apunta a `versions/868b0c824a88-26c7a96b` y arranca nativo.
- Limpieza: `distrobox rm` de `pengvin` y `pengvin-u24`; borrados `pv-u24`, `staging`, `src` y versión Arch antigua → **245 GiB libres**.
- `--stage optimize`: config RDNA2 escrita y validada; FSR 4 + FG DLLs instaladas.
- Script `gta-vi-steamos-setup.sh` con magnet y repo GitHub público (`SobusaDriver/gta-vi-steamos`).

### En curso / pendiente ⏳
1. ~~Esperar descarga al 100 %~~ ✅ (158,3 GB completados; torrent en seeding).
2. En Modo Escritorio: `bash ~/Games/GTAVI/scripts/launch-repack-installer.sh` → destino `Z:\\home\\deck\\Games\\GTAVI`; verificar `game/game_scarlett_master.exe`; integrity check.
3. `bash gta-vi-steamos-setup.sh --stage finish --clean-repack` → borra `parts/` + prefijo (~148 GiB) y valida config; confirmar ~208,8 GiB solo de juego.
4. Primer arranque de `pengvin gui` (warm-up de shaders 10+ min); probar en portátil y dock; ajustar FSR/FG en el menú de pausa si hace falta.
5. **Opcional:** shortcut de Game Mode para la WebUI de Transmission; artwork con SteamGridDB; desinstalar Transmission Flatpak y los 981 MiB de `.var/app` al terminar (`flatpak uninstall --user com.transmissionbt.Transmission`).

---

## 10. Fuentes y enlaces

- FitGirl #7381: https://fitgirl-repacks.site/grand-theft-auto-6-xbox-recompile/ (repack 147,4 GB, original 208,8 GB, Americas Launcher, instrucciones y mirrors).
- PengVIn en Radicle: `rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b` — explorer: https://radicle.network/nodes/oak.radicle.garden/rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b · API/seed HTTP: `https://oak.radicle.garden/rad:z2K8fticzSEZb5PF9YDFk2GHY3V3b.git`
- Fichas/contexto: https://portwatch-6.com/projects/pengvin/ · https://gtapcport.org/pengvin-gta-6 · https://portwatch-vi.xyz/ · https://portwatch-6.com/guides/gta-6-steam-deck/
- AmericasLauncher: https://github.com/isaac-btw/AmericasLauncher (Linux: `isaac-btw/AmericasLauncher-linux`, comunidad)
- ViceLauncher: https://luckyhead11.github.io/ViceLauncher/download.html
- Decky Loader: https://github.com/SteamDeckHomebrew/decky-loader/releases (v4.0.0)
- Radicle CLI installer: https://radicle.dev/install
- Transmission Flatpak: `com.transmissionbt.Transmission` (Flathub)
- Test comunitario Steam Deck OLED (Reddit r/GTA6PCRecomp): https://www.reddit.com/r/GTA6PCRecomp/comments/1yvi30j/

---

## 11. Actualización 31 dic 2026: cierre, bleeding edge y aprendizajes

### 11.1 Instalación del repack que sí funcionó
- **Descarga:** FitGirl #7381 completa; `fg-01..06.bin` verificados con `md5sum -c MD5/fitgirl-bins.md5` → **6/6 OK**. Los `Exit 253` y `ISDone.dll archive data corrupted` anteriores no eran corrupción de la descarga: venían de Wine/ISDone con poca RAM o workarounds (`WINE_LARGE_ADDRESS_AWARE=0`, casilla “Limit installer to 2 GB RAM”).
- **Instalador GUI** en Escritorio murió a ~55 % (115,4 GiB) con pico de 13,1 GB de RAM y `Exit 253`.
- **Vía buena: headless.** `gamescope --backend headless --xwayland-count 1 -w 1280 -h 800 -- ~/bin/umu-run setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOICONS /DIR=Z:\home\deck\Games\GTAVI /LOG=...` con prefijo Wine nuevo (`~/Games/umu/gtavi-installer`), Proton Experimental y sin límite de RAM. Tardó ~5 h (~14–19 MB/s variables); el progreso fiable es `du`/`du -sh game/` (el log de Inno solo muestra el wrapper `_Redist`).
- **Trampa final:** al terminar (02:47), QuickSFV.exe abrió una ventana “Finished” esperando clic y `dxwebsetup.exe` otra “Installing DirectX”; en headless nadie las ve y el instalador no vuelve. Se resolvió con `xdotool` sobre el Xwayland `:2` (`xdotool windowclose <win>`) y matando `dxwebsetup.exe`; entonces Inno terminó con **`INSTALLER_EXIT:0`**. Los redistributables Windows no hacen falta para PengVIn.
- **Watcher** (`watch-finalize.sh`): detectó `INSTALLER_EXIT:0`, `game_scarlett_master.exe` y tamaño; borró `parts/` (148 GiB) y dejó **185 GB libres**.

### 11.2 PengVIn: driver RADV y bleeding edge
- **RADV parcheado:** no basta el binario; `pengvin run --dry-run` devuelve **exit 11** hasta ejecutar **`pengvin setup mesa`** (mesa-26.3.1) dentro de Distrobox Ubuntu 24.04 con `git build-essential pkg-config ninja-build glslang-tools make flex bison libxcb*-dev libx11-xcb-dev libxrandr-dev libwayland-dev python3-venv libexpat1-dev zlib1g-dev`. Resultado en `~/.local/share/PengVIn/deps/mesa-inst` (~25 MB); `fsr4` en `deps/fsr4`. Validación final: `pengvin run --game ~/Games/GTAVI/game --dry-run` → **exit 0**.
- **Versiones:** se compiló bleeding `8462b442`+`e296278` y luego, tras detectar problemas de memoria/estabilidad, se volvió a un **build curado** sobre `7bc48e7` (main 0.3.3) + solo `04279a08` (texturas AMD 16/24 GB), `f61abcff` (pelo al sol/reflejos) y la parte GPU de `8462b442` (hair flashes/reflejos/VRR); sin mods/experimentos/dstorage/Nouveau/NVK. `origin/main` ya estaba en `7bc48e7` (31 dic); los fixes de render nuevos (incluido **hair flashes**, VRR con FG, reflejos parpadeantes, carga de texturas) viven en el commit de la rama inestable **`8462b442ba75`** (28 dic), que comparte árbol con el hotfix `868b0c8` y añade 15 commits. El intento de fusionar encima los 8 commits de `main` (instalador/distribución) chocó en `app.slint`/`pick.slint`, `gui/mod.rs`, `setup/nvidia.rs`, `install.sh` y traducciones; para el runtime se eligió la vía coherente: rama `bleeding3` = **`8462b442` + `e296278`** (fix de warnings/AVX-512 IFMA), y todo el instalador/distribución de `main` queda integrado en este script/repo y en el asset prebuilt del release. Compilación en Ubuntu 24.04 con el toolchain Rust del host (`~/.cargo`, 1.101.0) y `cargo build --release --locked -p pengvin --no-default-features --features launcher`.
- **`pengvin install --source ~/Games/GTAVI/PengVIn`** crea `versions/<commit>-<build>` y actualiza `current`; el shortcut de Steam apunta a `current/pengvin`, así que no hay que rehacerlo. La versión vieja se conserva para rollback.

### 11.3 Steam: shortcut, permisos y arte
- **Enlace limpio:** appid `4139931260` = `crc32(Exe + "Grand Theft Auto VI") | 0x80000000`, `Exe="/home/deck/.local/share/PengVIn/current/pengvin"`, `StartDir="/home/deck/Games/GTAVI/game"`, `LaunchOptions=run --config "/home/deck/.config/PengVIn/config.toml"`. Script: `add-steam-shortcut.py`.
- **Crítico:** editar `shortcuts.vdf` con Steam parado. En Game Mode `steam-launcher.service` se autoarranca; el script lo enmascara (`systemctl --user mask --runtime`), para, edita y arranca. **El archivo debe quedar 755**: en 644 Steam lo resetea a vacío (se perdieron los 8 shortcuts existentes; se restauraron desde backup).
- **Arte (corregido 31 dic):** `grid/<appid>.png` es la **wide capsule 920×430**, no una portada; poner ahí un vertical provoca la deformación extrema en “juegos recientes”. Queda `4139931260.png` = 920×430 con el póster completo “Claude Theft Auto” centrado sobre fondo blur, `4139931260p.png` = portada vertical 1200×1800 (recorte 2:3 solo en los lados) y `_hero.png` = 3840×1240 con el póster completo + fondo blur; `_logo.png`/`_icon.png` intactos. `set-gtavi-grid-art.sh` ya genera esos tres formatos. El arte original está en `~/Games/GTAVI/steam-grid-backup/actual/`.

### 11.4 Energía y rendimiento medido (Z2 Go, 33 W)
- **SimpleDeckyTDP v1.0.8** en Decky Loader (instalar con `sudo 7z x SimpleDeckyTDP.zip -o~/homebrew/plugins && sudo systemctl restart plugin_loader`). Default del plugin: 12 W, CPU Boost off, EPP `balance_power`. Recomendado: **TDP 33 W**, **CPU Boost ON**, GPU `BALANCE` (200–2200 MHz), **EPP `performance`** al compilar shaders / `balance_power` o `balance_performance` al jugar.
- **Antes (30 W, EPP balanceado):** 8 hilos a ~3,9 GHz, Tctl 94–100 °C, PPT 30–33 W → límite de potencia + térmico.
- **Ahora (33 W, EPP performance):** shaders a **4,34 GHz** (máx. ~4,37), Tctl ~88 °C, PPT pico 40,7 W; warm-up **~5 min 20 s** (21.970 shaders planificados en 54 s; caché 0,7→1,5 GiB). El +11 % de reloj rinde ~10 % menos tiempo de compilación; en juego GPU-bound importa más el 1 % low. En juego: PPT ~28–30 W, Tctl 60–79 °C, **~70 FPS** reportados por el usuario (~100 FPS en menús/escenas ligeras).
- **Pantalla:** `upscaler="fsr4"`, `upscaler_quality="balanced"`, `ray_tracing="off"`, **`frame_generation="off"`** (activarlo con `"fsr"` causó chispas/puntos blancos brillantes, bug documentado de FG en PengVIn 0.3.x), `menu_frame_rate="30"`, `preload="all"`, `keep_free="8G"`.
- **FSR 4 Model en RDNA2 (sin FP8):** `Auto`, `INT8 (RDNA 2)` o `Lite`; **no `FP8`**. `Lite` prioriza FPS y suele reducir artefactos. El fix específico de “hair flashes” requiere el build con los commits inestables.
- **Minimapa (GTA VI):** default de consola `Minimap = Dynamic`, `Compass = Off`; `Minimap & Compass (Dynamic)` es opcional.

### 11.5 Limpieza final
- Eliminados: repack (`parts/`), prefijo `~/Games/umu`, contenedores/imágenes Distrobox/Podman de build, target de compilación (~6 GB), Transmission Flatpak + daemon/config, inhibidor de suspensión, logs basura.
- Conservados: `~/Games/GTAVI/game` (208,8 GiB), `PengVIn` fuente + `~/.local/share/PengVIn` runtime/deps, `~/Games/GTAVI/art`, backups de arte y logs.
- Cachés borradas tras el build curado: `~/.cache/PengVIn` (2,5 GB), `~/.cache/mesa_shader_cache*` y `steamapps/shadercache/4139931260`; `frame_generation="off"`; SimpleDeckyTDP a 33 W/boost/performance. El script ofrece `--clean-caches` para repetir la limpieza en `finish`.


---

*Generado como runbook de trabajo; los valores de estado (porcentajes, espacio libre, tiempo) son la última lectura por SSH antes de que la Deck se durmiera.*
