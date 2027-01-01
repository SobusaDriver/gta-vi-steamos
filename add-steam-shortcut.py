#!/usr/bin/env python3
"""Add a clean 'Grand Theft Auto VI' non-Steam shortcut for PengVIn to Steam."""
import os, shutil, struct, subprocess, sys, zlib

HOME = os.path.expanduser("~")
import glob as _glob
_cands = [d for d in sorted(_glob.glob(os.path.join(HOME, ".local/share/Steam/userdata/*/config"))) if os.path.isfile(os.path.join(d, "shortcuts.vdf"))]
CONFIG = _cands[0] if _cands else os.path.join(HOME, ".local/share/Steam/userdata/247650321/config")
VDF = os.path.join(CONFIG, "shortcuts.vdf")
GRID = os.path.join(CONFIG, "grid")
EXE_RAW = os.path.join(HOME, ".local/share/PengVIn/current/pengvin")
CONFIG_TOML = os.path.join(HOME, ".config/PengVIn/config.toml")
GAME = os.path.join(HOME, "Games/GTAVI/game")
NAME = "Grand Theft Auto VI"


def quote(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$") + '"'


def parse_map(data, pos, depth=0):
    if depth > 32:
        raise ValueError("too deep")
    out = []
    while True:
        kind = data[pos]
        pos += 1
        if kind == 8:
            return out, pos
        end = data.index(0, pos)
        key = data[pos:end]
        pos = end + 1
        if kind == 0:
            val, pos = parse_map(data, pos, depth + 1)
        elif kind == 1:
            end = data.index(0, pos)
            val = data[pos:end]
            pos = end + 1
        elif kind in (2, 3, 4, 6):
            val = data[pos:pos + 4]
            pos += 4
        elif kind in (7, 10):
            val = data[pos:pos + 8]
            pos += 8
        else:
            raise ValueError(f"unsupported kind {kind} at {pos}")
        out.append([key, kind, val])
    return out, pos


def parse(data):
    if not data:
        return [[b"shortcuts", 0, []]]
    root, pos = parse_map(data, 0)
    if pos != len(data):
        raise ValueError("trailing data")
    return root


def encode_map(entries, out):
    for key, kind, val in entries:
        out.append(kind)
        out.extend(key)
        out.append(0)
        if kind == 0:
            encode_map(val, out)
        elif kind == 1:
            out.extend(val)
            out.append(0)
        else:
            out.extend(val)
    out.append(8)


def encode(root):
    out = bytearray()
    encode_map(root, out)
    return bytes(out)


def key_is(entry, name):
    return entry[0].lower() == name.lower().encode()


def find(entries, name):
    for e in entries:
        if key_is(e, name):
            return e
    return None


def setv(entries, name, kind, val):
    e = find(entries, name)
    b = name.encode()
    if e:
        e[0], e[1], e[2] = b, kind, val
    else:
        entries.append([b, kind, val])


def s(v):
    return (1, v.encode())


def i(v):
    return (2, struct.pack("<I", v))


def main():
    dry = "--dry-run" in sys.argv
    with open(VDF, "rb") as f:
        original = f.read()
    root = parse(original)
    sc = find(root, "shortcuts")
    if sc is None or sc[1] != 0:
        raise SystemExit("no shortcuts map")
    entries = sc[2]
    appids = set()
    for key, kind, val in entries:
        if kind == 0:
            a = find(val, "appid")
            if a and a[1] == 2:
                appids.add(struct.unpack("<I", a[2])[0])
        print("existing:", key, find(val, "AppName")[2].decode(errors="replace") if kind == 0 and find(val, "AppName") else "?")
    exe = quote(EXE_RAW)
    appid = zlib.crc32((exe + NAME).encode()) & 0xFFFFFFFF | 0x80000000
    icon = os.path.join(GRID, f"{appid}_icon.png")
    print("appid:", appid, "collision:", appid in appids)
    if dry:
        return
    if appid in appids:
        # existing entry: update in place only if it is ours (same id) - just leave it if present
        pass
    else:
        idx = 0
        keys = {e[0] for e in entries}
        while str(idx).encode() in keys:
            idx += 1
        entry = []
        setv(entry, "appid", *i(appid))
        setv(entry, "AppName", *s(NAME))
        setv(entry, "Exe", *s(exe))
        setv(entry, "StartDir", *s(quote(GAME)))
        setv(entry, "LaunchOptions", *s("run --config " + quote(CONFIG_TOML)))
        setv(entry, "icon", *s(icon))
        for k in ["IsHidden", "OpenVR", "Devkit", "DevkitOverrideAppID", "LastPlayTime"]:
            setv(entry, k, *i(0))
        for k in ["AllowDesktopConfig", "AllowOverlay"]:
            setv(entry, k, *i(1))
        for k in ["ShortcutPath", "DevkitGameID", "FlatpakAppID"]:
            setv(entry, k, *s(""))
        setv(entry, "tags", 0, [])
        entries.append([str(idx).encode(), 0, entry])
    data = encode(root)
    # round-trip check
    check = encode(parse(data))
    assert check == data
    if not dry:
        os.makedirs(GRID, exist_ok=True)
        splash = os.path.join(GAME, "xbs_splash.png")
        icon = os.path.join(GAME, "xbs_logo_150.png")
        logo = os.path.join(GAME, "xbs_logo_480.png")
        out_wide = os.path.join(GRID, f"{appid}.png")      # wide capsule 920x430
        out_port = os.path.join(GRID, f"{appid}p.png")     # portrait 1200x1800
        out_hero = os.path.join(GRID, f"{appid}_hero.png") # hero 3840x1240
        gen = False
        if shutil.which("ffmpeg"):
            try:
                subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", splash,
                    "-filter_complex",
                    "[0:v]split=2[bg][fg];[bg]scale=920:430:force_original_aspect_ratio=increase,crop=920:430,boxblur=25:2,eq=brightness=-0.12[bgb];[fg]scale=920:430:force_original_aspect_ratio=decrease[fgs];[bgb][fgs]overlay=(W-w)/2:(H-h)/2",
                    "-frames:v", "1", out_wide], check=True)
                subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", splash,
                    "-vf", "scale=1200:1800:force_original_aspect_ratio=increase,crop=1200:1800",
                    "-frames:v", "1", out_port], check=True)
                subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", splash,
                    "-filter_complex",
                    "[0:v]split=2[bg][fg];[bg]scale=3840:1240:force_original_aspect_ratio=increase,crop=3840:1240,boxblur=60:3,eq=brightness=-0.12[bgb];[fg]scale=3840:1240:force_original_aspect_ratio=decrease[fgs];[bgb][fgs]overlay=(W-w)/2:(H-h)/2",
                    "-frames:v", "1", out_hero], check=True)
                gen = True
            except Exception:
                gen = False
        if not gen:
            # Fallback sin ffmpeg: al menos respeta el rol de cada slot
            shutil.copyfile(splash, out_wide)
            shutil.copyfile(splash, out_port)
            shutil.copyfile(splash, out_hero)
        shutil.copyfile(icon, os.path.join(GRID, f"{appid}_icon.png"))
        shutil.copyfile(logo, os.path.join(GRID, f"{appid}_logo.png"))
        shutil.copyfile(VDF, VDF + ".bak.pengvin")
        tmp = VDF + ".tmp"
        with open(tmp, "wb") as f:
            f.write(data)
        os.replace(tmp, VDF)
        # SteamOS: si shortcuts.vdf queda 644 Steam lo resetea a vacío; debe ser 755.
        os.chmod(VDF, 0o755)
        print("written", VDF, "art", appid)


if __name__ == "__main__":
    main()
