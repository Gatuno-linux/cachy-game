# Changelog

## [3.2.2] - 2026-12-13

### Fixed
- Resolve Proton upscaler options by source before enforcing OptiScaler guards. A CLI version pin supplied through `--env` now overrides a global `fsr4=on`.
- Parse command prefixes once. Recognize `setsid -w`, `--wait`, Steam and env prefixes, remove managed `mangohud --dlsym` together, and preserve native application arguments ending in .exe.
- Remove conflicting inline MANGOHUD assignments and keep managed Gamescope settings unique, including explicit off and zero values.
- Compare proxy timestamps with Bash `-nt`, retaining subsecond precision and executable-directory priority.

### Packaging and tests
- The Arch recipe verifies a reproducible release asset with SHA-256. Run `packaging/source-archive.sh` from a clean checkout to reproduce it on stdout.
- Added regression coverage for launcher prefixes, actual child environments, option priority, mixed-case proxies, and fractional timestamps. The core limit remains inherited unless `--no-coredump` is requested.

## [3.2.1] - 2026-12-13
### Fixed
- **Case-insensitive proxy DLL detection:** `stat(2)`-only detection now matches any filename/extension casing (e.g., `DXGI.DLL`, `DxGi.DlL`), preserving directory priority and newest `mtime` selection.
- **Upscaler precedence and inherited env guards:** `--env` and `games.conf env=` are now applied before proxy upscaler guards; inherited or `--env` `PROTON_FSR4_UPGRADE`, `PROTON_FFX3_UPGRADE`, `PROTON_FSR3_UPGRADE`, `PROTON_XESS_UPGRADE`, and `PROTON_DLSS_UPGRADE` are neutralized when an OptiScaler proxy is active (`--fsr4=force` and `--proton-upscalers=on` remain supported).
- **Command-position wrapper parsing:** `mangohud`, `gamemoderun`, `falcon`, `game-performance`, `gamescope`, and recursive `cachy-game` checks only apply in command positions; literal arguments after the target application are preserved verbatim.
- **`cachy-wayland --no-wayland`:** restores `gamescope` before display auto-detection so `-W`, `-H`, and auto `-r` are preserved.
- **Native Linux `--wayland --gamescope`:** now passes `--expose-wayland` to `gamescope` alongside `SDL_VIDEODRIVER=wayland` and `SDL_VIDEO_DRIVER=wayland`.
- **Nested gamescope & `--gamescope-args` HUD guards:** `--no-gamescope` inside an outer `GAMESCOPE_WAYLAND_DISPLAY` no longer injects a duplicate `mangohud`; `--gamescope-args=--mangoapp` is deduplicated and dropped when `--hud=off`.
- **Explicit Proton tweak opt-outs:** `--no-proton-log`, `--no-low-latency`, `--no-wow64`, `--ntsync`, and `--no-fsr4-hud` now unset matching inherited environment variables.
- **`--no-game-performance` with `gamemoderun`:** preserves `gamemoderun` when `game-performance` is explicitly disabled (unless `falcond` is active).
- **Display detection (`xrandr`, DRM sysfs, KDE):** `xrandr` now matches active `*` refresh rates in any column; DRM sysfs extracts full connector names (`DP-2`, `HDMI-A-1`); `kscreen-doctor` strips ANSI once per stream.

### Changed
- **Core-dump limit preserved by default:** `ulimit -c` is no longer clamped silently when `--mangoapp` is active; opt in with `--no-coredump` or `CACHY_NO_COREDUMP=1`.
- `--status` now displays the global `*` rule from `games.conf` when present, clarifying local overrides alongside the detected VRR cap.

## [3.2.0] - 2026-12-12
### Restored
- Restored full **OptiScaler** `stat(2)`-only proxy DLL auto-detection (`dxgi`, `winmm`, `version`, `dbghelp`, `d3d12`, `wininet`, `winhttp`), safe `WINEDLLOVERRIDES` merge, `PROTONFIXES_DISABLE_UPSCALERS=1`, and automatic yield of `--fsr4=on|<ver>`, `--fsr3`, `--xess`, `--dlss` (with `--fsr4=force` override).
- Kept all Umbriel display auto-detection and `v3.1.0` Proton runtime tweaks (`--low-latency`, `--wow64`, `--no-ntsync`, `--proton-log`, `/dev/ntsync` status).

### Removed
- Removed `vkPost` integration (`--vkpost`, `--no-vkpost`, `CACHY_VKPOST`, `vkpost=`, `DISABLE_VKPOST=1`, and `vkpost` optdepend in `PKGBUILD`).

## [3.1.0] - 2026-12-12
### Added
- First-class Proton runtime tweaks (skipped cleanly on native Linux binaries, supported in CLI, `CACHY_*` env, and `games.conf`):
  - `--low-latency` / `--no-low-latency` (`low-latency=on|off`) → `PROTON_DXVK_LOWLATENCY=1` + `PROTON_VKD3D_LOWLATENCY=1` (Proton-CachyOS low-latency DXVK/VKD3D builds).
  - `--wow64` / `--no-wow64` (`wow64=on|off`) → `PROTON_USE_WOW64=1` (pure 64-bit WoW64).
  - `--no-ntsync` / `--ntsync` (`ntsync=on|off`) → `PROTON_NO_NTSYNC=1` (per-game escape hatch when kernel `/dev/ntsync` misbehaves).
  - `--proton-log` / `--no-proton-log` (`proton-log=on|off`) → `PROTON_LOG=1`.
- `--status` now reports `/dev/ntsync` availability.

## [3.0.0] - 2026-12-12
### Added
- First-class **`vkPost`** Vulkan post-processing integration (`--vkpost[=on|off|<conf>]`, `--no-vkpost`, `CACHY_VKPOST`, and `vkpost=` in `games.conf`).
- App-only `vkPost` injection **after `gamescope --`** (merged with `--gl=zink` into a single `env` invocation) so `gamescope` itself never loads `libvkpost.so`.
- Automatic per-game `<gamedir>/vkPost.conf` discovery with fallback to `~/.config/vkPost/vkPost.conf`, explicit `DISABLE_VKPOST=1` on `vkpost=off`, and `vkPost` status summary in `--status`.

### Removed
- Removed all OptiScaler / proxy DLL detection and override machinery (`--proxy`, `--no-proxy`, `--detect`, `--no-detect`, `--proton-upscalers`, `CACHY_PROXY`, `CACHY_DETECT`, `CACHY_PROTON_UPSCALERS`, `proxy=` in `games.conf`, `PROTONFIXES_DISABLE_UPSCALERS`, and `--fsr4=force`). Native Proton upscaler upgrades (`--fsr4`, `--fsr3`, `--xess`, `--dlss`) now run directly with zero directory-scanning overhead.

## [2.1.3] - 2026-12-12
### Added
- Native **Umbriel** compositor support in display auto-detection (`umbriel outputs`, gated by `UMBRIEL_SOCKET`): prefers the focused output, honors `--output=<connector>`, and ignores outputs reported as `Enabled: no` / `Power: off`. Covered by new tests.

## [2.1.2] - 2026-12-11
### Fixed
- Native Linux launches under `cachy-wayland` / `--wayland` now export **both** `SDL_VIDEODRIVER=wayland` (SDL2) and `SDL_VIDEO_DRIVER=wayland` (SDL3), ensuring modern SDL3 native games and recomps use native Wayland instead of falling back to XWayland.

## [2.1.1] - 2026-12-11
### Changed
- Native Proton upscaler flags (`--fsr4=on|<ver>`, `--fsr3=on|<ver>`, `--xess=on|<ver>`, `--dlss=on|<ver>`) now **automatically yield** when an OptiScaler proxy DLL is detected next to the game `.exe`, making it completely safe to set global defaults like `*  fsr4=on` in `games.conf` without conflicting with OptiScaler titles.
- `--fsr4=force` remains available to explicitly force `PROTON_FSR4_UPGRADE=1` even alongside an OptiScaler proxy.

## [2.1.0] - 2026-12-11
### Added
- Native Proton-CachyOS / GE-Proton upscaler upgrade flags (usable without OptiScaler):
  - `--fsr4=auto|off|on|force|<version>` (now accepts explicit versions such as `4.1.1`)
  - `--fsr4-hud` / `--no-fsr4-hud` (`PROTON_FSR4_INDICATOR=1`)
  - `--fsr3=off|on|<version>` (`PROTON_FFX3_UPGRADE` + `PROTON_FSR3_UPGRADE`)
  - `--xess=off|on|<version>` (`PROTON_XESS_UPGRADE`)
  - `--dlss=off|on|<version>` (`PROTON_DLSS_UPGRADE`)
- Full `games.conf` (`fsr4=`, `fsr4-hud=`, `fsr3=`, `xess=`, `dlss=`) and `CACHY_*` environment variable support for all native upscaler flags.
- Automatic collision warnings if native Proton upscaler upgrades are explicitly combined with an OptiScaler proxy DLL; skipped cleanly on native Linux binaries.

## [2.0.0] - 2026-12-11
### Added
- Multi-desktop monitor auto-detection (`niri`, `hyprctl`, `kscreen-doctor`, `wlr-randr`, `xrandr`, and DRM sysfs fallback) for `--res=auto` and `--fps=auto`.
- Automatic VRR headroom calculation (`~4%` below panel refresh rate, clamped 3–8 FPS for ≥75 Hz displays).
- HDR support (`--hdr` / `--no-hdr` / `hdr=on|off`): sets `DXVK_HDR=1` + `gamescope --hdr-enabled` (or `PROTON_ENABLE_HDR=1` under Wine Wayland).
- Multi-monitor connector selection (`--output=<name>` / `output=` -> `gamescope --prefer-output`).
- Internal render resolution option (`--render-res=WxH` / `render-res=` -> `gamescope -w/-h`).
- Window mode selector (`--mode=fullscreen|borderless|windowed` / `mode=`).
- Multi-vendor Vulkan ICD pinning (`--vk=radv|amdvlk|nvidia|intel|anv`).
- Detected display and GPU vendor summary in `--status`.
- Installer (`install.sh`), uninstaller (`uninstall.sh`), Arch/CachyOS `PKGBUILD`, automated test suite, and GitHub Actions CI.

### Changed
- Generalized defaults for any machine/monitor (removed hardcoded hardware/monitor values and legacy `PIKA_*` environment fallbacks).
- `gamemoderun` is now only stripped when CachyOS `game-performance` or `falcond` is present, improving compatibility with non-CachyOS distros.

## [1.5.4] - 2026-12-11
- Expanded `stat(2)`-only OptiScaler proxy DLL auto-detection to all 7 official proxy names (`dxgi`, `winmm`, `version`, `dbghelp`, `d3d12`, `wininet`, `winhttp`).
- Added `--unfocused-fps=N` (`gamescope -o`, default `60`, auto-clamped to `<= --fps`).
