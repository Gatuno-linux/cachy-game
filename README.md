# cachy-game

[![CI](https://github.com/Gatuno-linux/cachy-game/actions/workflows/ci.yml/badge.svg)](https://github.com/Gatuno-linux/cachy-game/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A single, zero-dependency Bash launch-option wrapper for **CachyOS** (and Arch/Linux) gaming — built for **Steam, Faugus, Heroic, Lutris, and CLI**.

Stop pasting brittle 300-character launch options into every game. Use **one line** everywhere:

```text
Steam                 : cachy-game -- %command%
Faugus                : cachy-game
Heroic / Lutris / CLI : cachy-game -- <command> [args...]
```

---

## Why `cachy-game`?

Linux gamers on CachyOS who combine **OptiScaler**, **gamescope**, **MangoHud**, **VRR/HDR**, and **Proton-CachyOS / GE-Proton** keep hitting the same friction:

- Remembering which OptiScaler proxy DLL (`dxgi`, `winmm`, `version`, `dbghelp`, `d3d12`, `wininet`, `winhttp`) each game uses and manually maintaining `WINEDLLOVERRIDES`.
- Proton-CachyOS / GE-Proton upscaler fixes (`PROTONFIXES_DISABLE_UPSCALERS`, `PROTON_FSR4_UPGRADE`) colliding with a manually installed OptiScaler.
- Duplicated overlays (`MANGOHUD=1` + `gamescope --mangoapp`), nested gamescope sessions, or `gamemoderun` conflicting with CachyOS `game-performance` / `falcond`.
- Re-typing monitor resolution, VRR FPS headroom, unfocused FPS cap, and HDR flags across multiple launchers.

`cachy-game` handles all of that in a single auditable Bash script with per-game declarative overrides (`games.conf`).

> **How does it compare to [ScopeBuddy](https://github.com/OpenGamingCollective/ScopeBuddy) or OptiScaler managers?**
> - **ScopeBuddy** focuses on general `gamescope` management for Steam/Bazzite.
> - **OptiTux / 0ptiscaler4linux / Optiscaler-Client** install/copy OptiScaler files into game folders.
> - **`cachy-game`** is a lightweight **runtime launch wrapper** for the CachyOS stack: it **never downloads, reads, or modifies** OptiScaler files — it matches directory entries and checks file metadata to auto-wire `WINEDLLOVERRIDES`, protects against Proton upscaler collisions, integrates `game-performance`, and works identically across Steam, Faugus (`umu-run`), Heroic, and Lutris.

---

## Key Features

- **OptiScaler proxy auto-detection (metadata only):** Checks the game `.exe` directory (and `STEAM_COMPAT_INSTALL_PATH`) for all 7 official OptiScaler proxy names (`dxgi`, `winmm`, `version`, `dbghelp`, `d3d12`, `wininet`, `winhttp`, case-insensitive, newest mtime wins), safely merges `WINEDLLOVERRIDES="<proxy>=n,b"`, and sets `PROTONFIXES_DISABLE_UPSCALERS=1`.
- **Automatic upgrade to the latest Proton FSR 4 / FSR 3 / XeSS / DLSS (no OptiScaler needed):** First-class flags for Proton-CachyOS and GE-Proton's built-in upscaler upgrades — `--fsr4=on` (or a pinned version like `--fsr4=4.1.1` → `PROTON_FSR4_UPGRADE`), `--fsr4-hud` (`PROTON_FSR4_INDICATOR=1`), `--fsr3=on`, `--xess=on`, and `--dlss=on`. Put `*  fsr4=on` once in `games.conf` and forget it: every FSR 3.1+ game without OptiScaler automatically pulls the latest FSR 4 from Proton-CachyOS / GE-Proton (including RDNA 2/3 INT8 and RDNA 4 FP8), while games with an OptiScaler proxy DLL **automatically yield to OptiScaler** with zero conflicts (use `--fsr4=force` to override).
- **Automatic display & VRR sweet-spot detection:** Detects active monitor resolution and refresh rate on **KDE Plasma** (`kscreen-doctor`), **Hyprland** (`hyprctl`), **Umbriel** (`umbriel outputs`), **Niri** (`niri msg`), **Sway/wlroots** (`wlr-randr`), **X11/XWayland** (`xrandr`), and **DRM sysfs** — automatically applying a VRR-safe `gamescope -r` cap (roughly `-4%`, clamped 3–8 FPS below panel Hz for ≥75 Hz displays) and `-o 60` when unfocused.
- **CachyOS-native performance integration:** Automatically wraps with `/usr/bin/game-performance` (CPU profile + `scx_loader` + idle inhibit), skips cleanly when `falcond` is active or on non-CachyOS distros, and strips conflicting `gamemoderun` prefixes on CachyOS.
- **`cachy-wayland` variant:** Symlinked entry point that runs games via `PROTON_ENABLE_WAYLAND=1` **without** `gamescope` (native Wayland client), with automatic `mangohud` fallback and `Proton-Wineland` awareness.
- **HDR, Multi-monitor & Multi-GPU ready:** Works across **AMD, NVIDIA, and Intel** GPUs *(daily-tested on AMD/RADV; NVIDIA/Intel feedback and PRs welcome)*. Supports `--hdr`, `--output=DP-2`, `--mode=fullscreen|borderless|windowed`, `--render-res=WxH`, `--vk=radv|amdvlk|nvidia|intel|anv`, and `--gl=mesa|zink` (applied after `gamescope --`).
- **Guard rails & observability:** Skips Wine logic on native Linux games, prevents `MANGOHUD=1` + `--mangoapp` double overlays, prevents nested gamescope, preserves the caller’s core limit by default, redacts secret env vars in logs, and provides `--dry-run`, `--explain`, `--status`, and `~/.local/state/cachy-game/last-run.log`.

---

## Installation

### Quick install (user space)

```bash
git clone https://github.com/Gatuno-linux/cachy-game.git
cd cachy-game
./install.sh
```

This installs:
- `~/.local/bin/cachy-game`
- `~/.local/bin/cachy-wayland` (symlink to `cachy-game`)
- `~/.config/cachy-game/games.conf` (only if not already present)

Make sure `~/.local/bin` is in your `PATH` (including for GUI launchers like Steam — e.g. via `~/.config/environment.d/path.conf` or `/etc/profile`).

### Arch / CachyOS package (`PKGBUILD`)

A ready-to-use `PKGBUILD` is included in [`packaging/PKGBUILD`](packaging/PKGBUILD) to install system-wide into `/usr/bin/cachy-game` and `/usr/bin/cachy-wayland`.

Run `cd packaging && makepkg -si` on Arch. The recipe checks the SHA-256 of the versioned release asset. To reproduce that archive, run `./packaging/source-archive.sh > /tmp/cachy-game.tar.gz` from the matching checkout. GitHub’s automatic source archives have different contents.

### Uninstall

```bash
./uninstall.sh
```

---

## Usage

### Launcher setup

| Launcher | Launch option / wrapper |
| :--- | :--- |
| **Steam** | `cachy-game -- %command%` |
| **Steam (native Wine Wayland, no gamescope)** | `cachy-wayland -- %command%` |
| **Faugus Launcher** | `cachy-game` *(Faugus appends `umu-run <exe>` automatically)* |
| **Heroic / Lutris** | Wrapper command: `cachy-game --` |
| **CLI** | `cachy-game -- <command> [args...]` |

### Useful commands

```bash
# Inspect your CachyOS gaming environment, detected monitor, and GPU(s)
cachy-game --status

# Preview the exact command without launching anything
cachy-game --dry-run -- /path/to/game.exe

# Preview + print every decision to stderr
cachy-game --dry-run --explain -- /path/to/game.exe

# Enable HDR and pin a specific monitor
cachy-game --hdr --output=DP-2 -- %command%

# Uncapped FPS and no unfocused throttle
cachy-game --fps=0 --unfocused-fps=0 -- %command%

# Disable gamescope for a single game, keep HUD via mangohud
cachy-game --no-gamescope -- %command%

# Force a specific OptiScaler proxy or disable proxy detection
cachy-game --proxy=winmm -- %command%
cachy-game --no-proxy -- %command%

# Use Proton-CachyOS / GE-Proton native upscaler upgrades (without OptiScaler)
cachy-game --fsr4=on --fsr4-hud -- %command%
cachy-game --fsr4=4.1.1 -- %command%
cachy-game --dlss=on -- %command%
cachy-game --xess=on -- %command%
```

---

## Per-Game Config (`~/.config/cachy-game/games.conf`)

Precedence order: **CLI flags > `CACHY_*` environment variables > specific rule > `*` global rule > auto-detection**.

```ini
# Global defaults (optional)
# fsr4=on enables Proton-CachyOS / GE-Proton's latest FSR 4 upgrade globally
# and automatically yields whenever an OptiScaler proxy DLL is detected!
*                             unfocused-fps=60 fsr4=on

# Match by executable basename (lowercase, no .exe)
horizon-zero-dawn-remastered  proxy=winmm
cyberpunk2077                 hdr=on render-res=1920x1080

# Match by Steam AppID
steam-730                     proxy=off hud=off
steam-1091500                 wayland=on gamescope=off hdr=on env=DXVK_HUD=0

# Match by Faugus / umu-run GAMEID, Heroic app name, or Lutris UUID
umu-123456                    fps=120 mode=borderless
```

See [`config/games.conf.example`](config/games.conf.example) for the complete list of keys and match patterns.

---

## Common Options Reference

| Flag | Env var | Default | Description |
| :--- | :--- | :--- | :--- |
| `--proxy=auto\|off\|<dll>` | `CACHY_PROXY` | `auto` | OptiScaler proxy DLL override (metadata only in `auto`) |
| `--res=auto\|WxH` | `CACHY_RES` | `auto` | Output resolution (`gamescope -W/-H`) |
| `--render-res=WxH` | `CACHY_RENDER_RES` | *(unset)* | Internal render resolution (`gamescope -w/-h`) |
| `--fps=auto\|0\|N` | `CACHY_FPS` | `auto` | Gamescope `-r` cap (`auto` = VRR sweet spot, `0` = uncapped) |
| `--unfocused-fps=0\|N` | `CACHY_UNFOCUSED_FPS` | `60` | Gamescope `-o` cap when unfocused (`0` = disabled) |
| `--output=<name>` | `CACHY_OUTPUT` | *(unset)* | Preferred display connector (`--prefer-output`) |
| `--mode=fullscreen\|borderless\|windowed` | `CACHY_MODE` | `fullscreen` | Gamescope window mode (`-f` / `-b` / windowed) |
| `--hdr` / `--no-hdr` | `CACHY_HDR` | `off` | Enable HDR (`DXVK_HDR=1` + `--hdr-enabled` / `PROTON_ENABLE_HDR=1`) |
| `--hud=on\|off` | `CACHY_HUD` | `on` | `--mangoapp` inside gamescope, `mangohud` outside |
| `--low-latency` / `--no-low-latency` | `CACHY_LOW_LATENCY` | `off` | Export `PROTON_DXVK_LOWLATENCY=1` + `PROTON_VKD3D_LOWLATENCY=1` (Proton-CachyOS) |
| `--wow64` / `--no-wow64` | `CACHY_WOW64` | `off` | Export `PROTON_USE_WOW64=1` (pure 64-bit WoW64 mode) |
| `--ntsync` / `--no-ntsync` | `CACHY_NTSYNC` | `on` | `off` exports `PROTON_NO_NTSYNC=1` (per-game escape hatch) |
| `--proton-log` / `--no-proton-log` | `CACHY_PROTON_LOG` | `off` | Export `PROTON_LOG=1` (Proton debug log) |
| `--gamescope` / `--no-gamescope` | `CACHY_GAMESCOPE` | `on` | Enable/disable gamescope (`off` by default on `cachy-wayland`) |
| `--game-performance` / `--no-game-performance` | `CACHY_GAME_PERFORMANCE` | `on` | Wrap with CachyOS `game-performance` when available |
| `--wayland` / `--no-wayland` | `CACHY_WAYLAND` | `0` | Enable `PROTON_ENABLE_WAYLAND=1` (`1` by default on `cachy-wayland`) |
| `--fsr4=auto\|off\|on\|force\|<ver>` | `CACHY_FSR4` | `auto` | `PROTON_FSR4_UPGRADE`: `on`/`<ver>` auto-yields to OptiScaler; `force` overrides |
| `--fsr4-hud` / `--no-fsr4-hud` | `CACHY_FSR4_HUD` | `off` | Export `PROTON_FSR4_INDICATOR=1` (on-screen FSR4 HUD) |
| `--fsr3=off\|on\|<ver>` | `CACHY_FSR3` | `off` | Export `PROTON_FFX3_UPGRADE` + `PROTON_FSR3_UPGRADE` |
| `--xess=off\|on\|<ver>` | `CACHY_XESS` | `off` | Export `PROTON_XESS_UPGRADE` |
| `--dlss=off\|on\|<ver>` | `CACHY_DLSS` | `off` | Export `PROTON_DLSS_UPGRADE` |
| `--proton-upscalers=auto\|on\|off` | `CACHY_PROTON_UPSCALERS` | `auto` | Set `PROTONFIXES_DISABLE_UPSCALERS=1` when a proxy is active |
| `--vk=radv\|amdvlk\|nvidia\|intel\|anv` | `CACHY_VK` | *(unset)* | Pin `VK_ICD_FILENAMES` |
| `--gl=mesa\|zink` | `CACHY_GL` | *(unset)* | OpenGL driver override (app-only) |
| `--env="VAR=1 VAR2=2"` | `CACHY_EXTRA_ENV` | *(unset)* | Extra environment variables (repeatable) |
| `--no-coredump` / `--coredump` | `CACHY_NO_COREDUMP` | `0` | Set the core limit to zero for the launch tree or preserve the inherited limit. This does not prevent application crashes. |
| `--gamescope-args="..."` | `CACHY_GAMESCOPE_ARGS` | *(unset)* | Extra unmanaged Gamescope flags (repeatable) |

Run `cachy-game --help` for the full list.

---

### Combining launcher options

Use `--fsr4=4.1.1` or `--env=PROTON_FSR4_UPGRADE=4.1.1` to override a global `fsr4=on`. For upscalers, dedicated options win ties at the same priority. Proxy protection runs last. Only `--fsr4=force` requests FSR4 alongside a proxy. Automatic detection compares subsecond modification times within the first matching directory.

Use the dedicated options for FPS, background FPS, output and render sizes, HUD, adaptive sync, cursor grab and HDR. The wrapper ignores duplicates of these settings in `--gamescope-args`, including when a managed feature is off. Other flags such as `--sharpness 3` pass through. Use `--explain` to see ignored settings.

The launcher recognizes command prefixes such as `setsid --wait`, `env` and Steam launch wrappers. It removes managed `mangohud --dlsym` and inline `MANGOHUD` assignments before launching the application. A native program receiving a filename ending in `.exe` stays native. Use an explicit Wine, Proton or umu-run command for a Windows application.

## Troubleshooting

1. **Check what `cachy-game` actually ran:**
   ```bash
   cat ~/.local/state/cachy-game/last-run.log
   ```
2. **Test a launch without starting the game:**
   ```bash
   cachy-game --dry-run --explain -- /path/to/game.exe
   ```
3. **Black screen in gamescope:** try `--backend=sdl` or `--backend=wayland`, or switch that title to `cachy-wayland`.
4. **OptiScaler overlay (`Insert`) loses focus under `cachy-wayland`:** use `cachy-game` (gamescope) for that title — `winewayland.drv` has known focus quirks with some overlays.

---

## Scope & Disclaimer

- `cachy-game` does **not** download, bundle, read, hash, or modify OptiScaler or any game files. Proxy detection matches filenames and compares metadata only.
- `cachy-game` is **not** an anti-cheat bypass. Never use DLL injectors/proxies in online games with anti-cheat; use `--no-proxy` or `proxy=off` in `games.conf` for those titles.

---

## License

[MIT](LICENSE)
