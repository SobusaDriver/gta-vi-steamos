# GTA VI en SteamOS con PengVIn

Runbook y script de automatización para ejecutar GTA VI (dump/recompilación Xbox Series v1.0.2.1) en SteamOS/Steam Deck con **PengVIn 0.3.3** (runtime nativo Linux Vulkan/RADV, sin Wine ni Proton).

> **Aviso legal:** el material es para uso personal con una copia de GTA VI que poseas legalmente. Los repacks, launchers y recompiladores son proyectos comunitarios de terceros; Rockstar no ofrece versión oficial PC/Linux. No distribuyas contenido del juego ni enlaces de descarga.

## Contenido

- [`GTA-VI-STEAMOS.md`](GTA-VI-STEAMOS.md) — documento completo: contexto, hardware, requisitos, decisiones y porqués, procedimiento fase a fase, optimizaciones para RDNA2/Steam Deck, integración Steam/Decky, troubleshooting y estado.
- [`gta-vi-steamos-setup.sh`](gta-vi-steamos-setup.sh) — automatización en la Deck (usuario `deck`, sin `sudo`) con el magnet del repack FitGirl #7381 incluido.

## Uso rápido (en la Steam Deck)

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

SteamOS 3.9.10, AMD Ryzen Z2 Go (RDNA2 Rembrandt), 16 GB RAM compartida, NVMe 941 GB, Mesa 26.2 RADV. Requiere ~356 GB de espacio libre en el pico (repack 147,4 GiB + instalado 208,8 GiB) antes de borrar el repack.
