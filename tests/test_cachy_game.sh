#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_DIR/bin/cachy-game"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

MOCK_BIN="$TMP_ROOT/mock-bin"
FAKE_HOME="$TMP_ROOT/home"
FAKE_GAME="$TMP_ROOT/game"
mkdir -p "$MOCK_BIN" "$FAKE_HOME/.config/cachy-game" "$FAKE_HOME/.local/state/cachy-game" "$FAKE_GAME"

# Mock external binaries so tests are 100% deterministic in CI and locally
for b in gamescope mangoapp mangohud; do
    printf '#!/usr/bin/env bash\nexit 0\n' >"$MOCK_BIN/$b"
    chmod +x "$MOCK_BIN/$b"
done
ln -sfn "$SCRIPT" "$MOCK_BIN/cachy-wayland"
: >"$FAKE_GAME/TestGame.exe"

PASS=0
FAIL=0

assert_contains() {
    local name="$1" haystack="$2" needle="$3"
    if [[ "$haystack" == *"$needle"* ]]; then
        PASS=$((PASS + 1))
    else
        printf 'FAIL [%s]: expected to contain:\n  %s\nactual:\n  %s\n' "$name" "$needle" "$haystack" >&2
        FAIL=$((FAIL + 1))
    fi
}

assert_not_contains() {
    local name="$1" haystack="$2" needle="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        PASS=$((PASS + 1))
    else
        printf 'FAIL [%s]: expected NOT to contain:\n  %s\nactual:\n  %s\n' "$name" "$needle" "$haystack" >&2
        FAIL=$((FAIL + 1))
    fi
}

assert_eq() {
    local name="$1" actual="$2" expected="$3"
    if [[ "$actual" == "$expected" ]]; then
        PASS=$((PASS + 1))
    else
        printf 'FAIL [%s]: expected:\n  %s\nactual:\n  %s\n' "$name" "$expected" "$actual" >&2
        FAIL=$((FAIL + 1))
    fi
}

assert_fails() {
    local name="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        printf 'FAIL [%s]: expected non-zero exit code\n' "$name" >&2
        FAIL=$((FAIL + 1))
    else
        PASS=$((PASS + 1))
    fi
}

run_cg() {
    env -i \
        HOME="$FAKE_HOME" \
        PATH="$MOCK_BIN:/usr/bin:/bin" \
        XDG_CONFIG_HOME="$FAKE_HOME/.config" \
        XDG_STATE_HOME="$FAKE_HOME/.local/state" \
        "$@"
}

# 1. Basic gamescope launch with explicit res/fps/unfocused-fps
out=$(run_cg "$SCRIPT" --dry-run --res=2560x1440 --fps=158 --unfocused-fps=60 -- "$FAKE_GAME/TestGame.exe")
assert_contains "basic-res" "$out" "-W 2560 -H 1440"
assert_contains "basic-fps" "$out" "-r 158 -o 60 -f"
assert_contains "basic-mangoapp" "$out" "--mangoapp"

# 2. Unfocused FPS clamping & disabling
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=45 -- "$FAKE_GAME/TestGame.exe")
assert_contains "unfocused-clamp" "$out" "-r 45 -o 45"

out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=144 --unfocused-fps=0 -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "unfocused-off" "$out" " -o "

# 3. Display auto-detect: Niri (164.958Hz -> 165Hz -> VRR cap 159)
cat >"$MOCK_BIN/niri" <<'EOF'
#!/usr/bin/env bash
cat <<'OUT'
Output "Test Monitor" (DP-2)
  Current mode: 2560x1440 @ 164.958 Hz
OUT
EOF
chmod +x "$MOCK_BIN/niri"
out=$(run_cg env NIRI_SOCKET=/tmp/fake.sock "$SCRIPT" --dry-run -- "$FAKE_GAME/TestGame.exe")
assert_contains "autodetect-niri-res" "$out" "-W 2560 -H 1440"
assert_contains "autodetect-niri-vrr" "$out" "-r 159"
rm -f "$MOCK_BIN/niri"

# 3b. Display auto-detect: Umbriel (disabled output skipped, focused preferred, --output honored)
cat >"$MOCK_BIN/umbriel" <<'EOF'
#!/usr/bin/env bash
cat <<'OUT'
HDMI-A-1 "Disabled Panel (HDMI-A-1)"
  Enabled: no
  Power: off
  Focused: no
  Modes:
    3840x2160 @ 60.000 Hz (current)
DP-1 "Side Monitor (DP-1)"
  Enabled: yes
  Power: on
  Focused: no
  Modes:
    1920x1080 @ 60.000 Hz (current)
DP-2 "Main Monitor (DP-2)"
  Enabled: yes
  Power: on
  Focused: yes
  Modes:
    2560x1440 @ 179.999 Hz
    2560x1440 @ 164.958 Hz (current)
OUT
EOF
chmod +x "$MOCK_BIN/umbriel"
out=$(run_cg env UMBRIEL_SOCKET=/tmp/fake.sock "$SCRIPT" --dry-run -- "$FAKE_GAME/TestGame.exe")
assert_contains "autodetect-umbriel-focused-res" "$out" "-W 2560 -H 1440"
assert_contains "autodetect-umbriel-vrr" "$out" "-r 159"
out=$(run_cg env UMBRIEL_SOCKET=/tmp/fake.sock "$SCRIPT" --dry-run --output=DP-1 -- "$FAKE_GAME/TestGame.exe")
assert_contains "autodetect-umbriel-output-pref" "$out" "-W 1920 -H 1080"
out=$(run_cg env UMBRIEL_SOCKET=/tmp/fake.sock "$SCRIPT" --dry-run --output=HDMI-A-1 -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "autodetect-umbriel-disabled-skipped" "$out" "-W 3840"
rm -f "$MOCK_BIN/umbriel"

# 4. Display auto-detect: KDE Plasma kscreen-doctor (3440x1440@175* -> VRR cap 168)
cat >"$MOCK_BIN/kscreen-doctor" <<'EOF'
#!/usr/bin/env bash
printf 'Output: 1 DP-1\n\tModes:  0:3440x1440@175*!  1:3440x1440@60\n'
EOF
chmod +x "$MOCK_BIN/kscreen-doctor"
out=$(run_cg env XDG_CURRENT_DESKTOP=KDE "$SCRIPT" --dry-run -- "$FAKE_GAME/TestGame.exe")
assert_contains "autodetect-kde-res" "$out" "-W 3440 -H 1440"
assert_contains "autodetect-kde-vrr" "$out" "-r 168"
rm -f "$MOCK_BIN/kscreen-doctor"

# 5. Display auto-detect: Hyprland (60Hz panel -> stays 60, not under-capped)
cat >"$MOCK_BIN/hyprctl" <<'EOF'
#!/usr/bin/env bash
cat <<'OUT'
Monitor HDMI-A-1 (ID 0):
	1920x1080@60.00000 at 0x0
	focused: yes
OUT
EOF
chmod +x "$MOCK_BIN/hyprctl"
out=$(run_cg env HYPRLAND_INSTANCE_SIGNATURE=fake "$SCRIPT" --dry-run -- "$FAKE_GAME/TestGame.exe")
assert_contains "autodetect-hypr-res" "$out" "-W 1920 -H 1080"
assert_contains "autodetect-hypr-60hz" "$out" "-r 60"
rm -f "$MOCK_BIN/hyprctl"

# 6. OptiScaler proxy auto-detection (all 7 DLLs, mtime priority, merge WINEDLLOVERRIDES)
for dll in dxgi winmm version dbghelp d3d12 wininet winhttp; do
    d="$TMP_ROOT/proxy-$dll"
    mkdir -p "$d"
    : >"$d/Game.exe"
    : >"$d/${dll}.dll"
    out=$(run_cg env WINEDLLOVERRIDES="foo=n" "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- "$d/Game.exe")
    assert_contains "proxy-$dll-override" "$out" "WINEDLLOVERRIDES=\"foo=n;${dll}=n,b\""
    assert_contains "proxy-$dll-upscalers" "$out" "PROTONFIXES_DISABLE_UPSCALERS=1"
done

# 7. Native Linux binary skips WINEDLLOVERRIDES even if dxgi.dll sits next to it
d_nat="$TMP_ROOT/native-game"
mkdir -p "$d_nat"
printf '#!/usr/bin/env bash\nexit 0\n' >"$d_nat/native_bin"
chmod +x "$d_nat/native_bin"
: >"$d_nat/dxgi.dll"
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- "$d_nat/native_bin")
assert_not_contains "native-no-winedll" "$out" "WINEDLLOVERRIDES"

# 8. cachy-wayland symlink variant + HDR
out=$(run_cg "$MOCK_BIN/cachy-wayland" --dry-run --hdr -- "$FAKE_GAME/TestGame.exe")
assert_contains "wayland-env" "$out" "PROTON_ENABLE_WAYLAND=1"
assert_contains "wayland-hdr-dxvk" "$out" "DXVK_HDR=1"
assert_contains "wayland-hdr-proton" "$out" "PROTON_ENABLE_HDR=1"
assert_contains "wayland-mangohud" "$out" "mangohud"
assert_not_contains "wayland-no-gamescope" "$out" "gamescope"

# 8b. cachy-wayland --no-wayland --hdr falls back to gamescope without PROTON_ENABLE_HDR
out=$(run_cg "$MOCK_BIN/cachy-wayland" --dry-run --no-wayland --hdr --res=1920x1080 --fps=60 -- "$FAKE_GAME/TestGame.exe")
assert_contains "wayland-fallback-gs" "$out" "gamescope"
assert_contains "wayland-fallback-hdr-flag" "$out" "--hdr-enabled"
assert_not_contains "wayland-fallback-no-proton-hdr" "$out" "PROTON_ENABLE_HDR=1"

# 8c. cachy-wayland on native Linux binary exports both SDL2 and SDL3 Wayland vars
out=$(run_cg "$MOCK_BIN/cachy-wayland" --dry-run -- "$d_nat/native_bin")
assert_contains "wayland-native-sdl2" "$out" "SDL_VIDEODRIVER=wayland"
assert_contains "wayland-native-sdl3" "$out" "SDL_VIDEO_DRIVER=wayland"
assert_not_contains "wayland-native-no-proton" "$out" "PROTON_ENABLE_WAYLAND"

# 9. HDR + multi-monitor + render-res + borderless mode inside gamescope
out=$(run_cg "$SCRIPT" --dry-run --res=3840x2160 --render-res=2560x1440 --fps=116 --hdr --output=DP-2 --mode=borderless -- "$FAKE_GAME/TestGame.exe")
assert_contains "gs-hdr-env" "$out" "DXVK_HDR=1"
assert_contains "gs-hdr-flag" "$out" "--hdr-enabled"
assert_contains "gs-output" "$out" "--prefer-output DP-2"
assert_contains "gs-render-res" "$out" "-w 2560 -h 1440"
assert_contains "gs-borderless" "$out" " -b "

# 10. games.conf precedence (CLI > env > specific > '*')
cat >"$FAKE_HOME/.config/cachy-game/games.conf" <<'EOF'
*         res=1920x1080 fps=120 unfocused-fps=30
testgame  fps=90 proxy=winmm hdr=on
EOF
out=$(run_cg "$SCRIPT" --dry-run -- "$FAKE_GAME/TestGame.exe")
assert_contains "conf-star-res" "$out" "-W 1920 -H 1080"
assert_contains "conf-spec-fps" "$out" "-r 90 -o 30"
assert_contains "conf-spec-proxy" "$out" 'WINEDLLOVERRIDES="winmm=n,b"'
assert_contains "conf-spec-hdr" "$out" "--hdr-enabled"

out=$(run_cg "$SCRIPT" --dry-run --fps=75 --no-hdr -- "$FAKE_GAME/TestGame.exe")
assert_contains "conf-cli-wins-fps" "$out" "-r 75"
assert_not_contains "conf-cli-wins-hdr" "$out" "--hdr-enabled"
rm -f "$FAKE_HOME/.config/cachy-game/games.conf"

# 11. Guard rails: MANGOHUD=1 unset with --mangoapp, nested gamescope skipped, ENV_BLOCK, FSR4+proxy, zink placement
out=$(run_cg env MANGOHUD=1 "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "guard-mangohud-env" "$out" "MANGOHUD=1"

out=$(run_cg env GAMESCOPE_WAYLAND_DISPLAY=gamescope-0 "$SCRIPT" --dry-run -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "guard-nested-gs" "$out" "gamescope"

out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --env="WINEPREFIX=/tmp/bad TEST_OK=1" -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "guard-env-block" "$out" "WINEPREFIX=/tmp/bad"
assert_contains "guard-env-allow" "$out" "TEST_OK=1"

out=$(run_cg env PROTON_FSR4_UPGRADE=1 "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --proxy=dxgi -- "$FAKE_GAME/TestGame.exe")
assert_contains "guard-fsr4-proxy" "$out" "PROTON_FSR4_UPGRADE=0"

out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --gl=zink -- "$FAKE_GAME/TestGame.exe")
assert_contains "gl-zink-after-gs" "$out" "-- env MESA_LOADER_DRIVER_OVERRIDE=zink"

# 12. Native Proton upscaler flags (FSR4 version, FSR4 HUD, FSR3, XeSS, DLSS)
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --fsr4=4.1.1 --fsr4-hud -- "$FAKE_GAME/TestGame.exe")
assert_contains "upscaler-fsr4-ver" "$out" "PROTON_FSR4_UPGRADE=4.1.1"
assert_contains "upscaler-fsr4-hud" "$out" "PROTON_FSR4_INDICATOR=1"

out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --fsr3=on --xess=on --dlss=on -- "$FAKE_GAME/TestGame.exe")
assert_contains "upscaler-ffx3" "$out" "PROTON_FFX3_UPGRADE=1"
assert_contains "upscaler-fsr3" "$out" "PROTON_FSR3_UPGRADE=1"
assert_contains "upscaler-xess" "$out" "PROTON_XESS_UPGRADE=1"
assert_contains "upscaler-dlss" "$out" "PROTON_DLSS_UPGRADE=1"

# Native Linux game skips Proton upscaler env vars
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --fsr4=on --fsr4-hud --dlss=on -- "$d_nat/native_bin")
assert_not_contains "upscaler-native-no-fsr4" "$out" "PROTON_FSR4_UPGRADE"
assert_not_contains "upscaler-native-no-hud" "$out" "PROTON_FSR4_INDICATOR"
assert_not_contains "upscaler-native-no-dlss" "$out" "PROTON_DLSS_UPGRADE"

# games.conf upscaler keys
cat >"$FAKE_HOME/.config/cachy-game/games.conf" <<'EOF'
testgame  fsr4=4.1.1 fsr4-hud=on xess=on
EOF
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- "$FAKE_GAME/TestGame.exe")
assert_contains "conf-fsr4-ver" "$out" "PROTON_FSR4_UPGRADE=4.1.1"
assert_contains "conf-fsr4-hud" "$out" "PROTON_FSR4_INDICATOR=1"
assert_contains "conf-xess" "$out" "PROTON_XESS_UPGRADE=1"
rm -f "$FAKE_HOME/.config/cachy-game/games.conf"

# Auto-yield to OptiScaler proxy when fsr4=on / version / fsr3 / xess / dlss, vs fsr4=force override
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --proxy=dxgi --fsr4=on --fsr3=on --xess=on --dlss=on -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "yield-fsr4-on" "$out" "PROTON_FSR4_UPGRADE=1"
assert_not_contains "yield-fsr3-on" "$out" "PROTON_FFX3_UPGRADE=1"
assert_not_contains "yield-xess-on" "$out" "PROTON_XESS_UPGRADE=1"
assert_not_contains "yield-dlss-on" "$out" "PROTON_DLSS_UPGRADE=1"
assert_contains "yield-keeps-proxy" "$out" 'WINEDLLOVERRIDES="dxgi=n,b"'

out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --proxy=dxgi --fsr4=force -- "$FAKE_GAME/TestGame.exe" 2>/dev/null)
assert_contains "force-fsr4-with-proxy" "$out" "PROTON_FSR4_UPGRADE=1"

# 12b. Proton runtime tweaks (--low-latency, --wow64, --no-ntsync, --proton-log)
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --low-latency --wow64 --no-ntsync --proton-log -- "$FAKE_GAME/TestGame.exe")
assert_contains "tweak-dxvk-ll" "$out" "PROTON_DXVK_LOWLATENCY=1"
assert_contains "tweak-vkd3d-ll" "$out" "PROTON_VKD3D_LOWLATENCY=1"
assert_contains "tweak-wow64" "$out" "PROTON_USE_WOW64=1"
assert_contains "tweak-no-ntsync" "$out" "PROTON_NO_NTSYNC=1"
assert_contains "tweak-proton-log" "$out" "PROTON_LOG=1"

# Native Linux binary skips Proton runtime tweaks
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --low-latency --wow64 --no-ntsync --proton-log -- "$d_nat/native_bin")
assert_not_contains "tweak-native-no-ll" "$out" "PROTON_DXVK_LOWLATENCY"
assert_not_contains "tweak-native-no-wow64" "$out" "PROTON_USE_WOW64"
assert_not_contains "tweak-native-no-ntsync" "$out" "PROTON_NO_NTSYNC"
assert_not_contains "tweak-native-no-log" "$out" "PROTON_LOG"

# games.conf runtime tweaks + CLI override
cat >"$FAKE_HOME/.config/cachy-game/games.conf" <<'EOF'
testgame  low-latency=on wow64=on ntsync=off proton-log=on
EOF
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- "$FAKE_GAME/TestGame.exe")
assert_contains "conf-tweak-ll" "$out" "PROTON_VKD3D_LOWLATENCY=1"
assert_contains "conf-tweak-wow64" "$out" "PROTON_USE_WOW64=1"
assert_contains "conf-tweak-no-ntsync" "$out" "PROTON_NO_NTSYNC=1"
assert_contains "conf-tweak-log" "$out" "PROTON_LOG=1"
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --no-low-latency --ntsync -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "conf-tweak-cli-ll-off" "$out" "PROTON_VKD3D_LOWLATENCY"
assert_not_contains "conf-tweak-cli-ntsync-on" "$out" "PROTON_NO_NTSYNC"
rm -f "$FAKE_HOME/.config/cachy-game/games.conf"

# 13. Sanity error checks
assert_fails "err-unexpanded-command" run_cg "$SCRIPT" --dry-run -- %command%
assert_fails "err-recursive-call" run_cg "$SCRIPT" --dry-run -- cachy-game /bin/true
assert_fails "err-no-command" run_cg "$SCRIPT" --dry-run

# 14. Audit hardening (v3.2.1)
# Case-insensitive proxy DLL detection (DxGi.DlL / DXGI.DLL)
d_case="$TMP_ROOT/game_case"
mkdir -p "$d_case"
: >"$d_case/Game.exe"
: >"$d_case/DxGi.DlL"
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- "$d_case/Game.exe")
assert_contains "case-insensitive-dll" "$out" 'WINEDLLOVERRIDES="dxgi=n,b"'

# Use a named Wine stand-in. A filename argument alone cannot identify Wine.
cat >"$MOCK_BIN/wine" <<'EOF'
#!/usr/bin/env bash
case "$2" in
    xess) printf '%s' "${PROTON_XESS_UPGRADE:-0}" ;;
    log) printf '%s' "${PROTON_LOG:-0}" ;;
esac
EOF
chmod +x "$MOCK_BIN/wine"

# --env upscaler and inherited PROTON_XESS_UPGRADE neutralized with proxy
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --env=PROTON_FSR4_UPGRADE=1 -- "$d_case/Game.exe")
assert_not_contains "env-fsr4-yields-to-proxy" "$out" "PROTON_FSR4_UPGRADE=1"
out=$(run_cg env PROTON_XESS_UPGRADE=1 "$SCRIPT" --no-gamescope --hud=off --no-game-performance -- wine "$d_case/Game.exe" xess)
assert_eq "inherited-xess-cleared" "$out" "0"

# Explicit --no-proton-log unsets inherited PROTON_LOG=1
out=$(run_cg env PROTON_LOG=1 "$SCRIPT" --no-gamescope --hud=off --no-game-performance --no-proton-log -- wine "$d_case/Game.exe" log)
assert_eq "explicit-no-proton-log-unsets" "$out" "0"

# Literal args after app are preserved (mangohud / gamescope not treated as wrappers)
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- /usr/bin/printf '%s' mangohud)
assert_contains "literal-arg-mangohud" "$out" "mangohud"
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- /usr/bin/printf '%s' gamescope)
assert_contains "literal-arg-gamescope-not-nested" "$out" "-r 60"

# cachy-wayland --no-wayland restores gamescope before display auto-detect
cat >"$MOCK_BIN/umbriel" <<'EOF'
#!/usr/bin/env bash
printf 'DP-2 "Test"\n   Focused: yes\n   2560x1440 @ 164.958 Hz (current)\n'
EOF
chmod +x "$MOCK_BIN/umbriel"
out=$(run_cg env UMBRIEL_SOCKET=mock "$MOCK_BIN/cachy-wayland" --dry-run --no-wayland -- "$FAKE_GAME/TestGame.exe")
assert_contains "wayland-no-wayland-res" "$out" "-W 2560 -H 1440"

# Native Linux --wayland --gamescope adds --expose-wayland
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --wayland --gamescope -- "$d_nat/native_bin")
assert_contains "native-wayland-gamescope-expose" "$out" "--expose-wayland"

# Nested GAMESCOPE_WAYLAND_DISPLAY + --no-gamescope does not inject mangohud
out=$(run_cg env GAMESCOPE_WAYLAND_DISPLAY=outer "$SCRIPT" --dry-run --no-gamescope -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "nested-no-gamescope-no-mangohud" "$out" "mangohud"

# --gamescope-args=--mangoapp deduplicated and dropped under --hud=off
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --hud=off --gamescope-args=--mangoapp -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "hud-off-blocks-extra-mangoapp" "$out" "--mangoapp"
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --gamescope-args=--mangoapp -- "$FAKE_GAME/TestGame.exe")
_mc=$(grep -o -- '--mangoapp' <<<"$out" | wc -l)
assert_eq "dedup-extra-mangoapp" "$_mc" "1"

# --no-game-performance preserves gamemoderun
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --no-game-performance -- gamemoderun "$d_nat/native_bin")
assert_contains "no-gp-keeps-gamemoderun" "$out" "gamemoderun"

# xrandr active rate on second column
cat >"$MOCK_BIN/xrandr" <<'EOF'
#!/usr/bin/env bash
printf 'DP-2 connected primary 1920x1080+0+0\n   1920x1080  144.00  120.00*+  60.00\n'
EOF
chmod +x "$MOCK_BIN/xrandr"
out=$(run_cg env UMBRIEL_SOCKET='' WAYLAND_DISPLAY='' DISPLAY=':mock' "$SCRIPT" --dry-run --fps=auto -- "$FAKE_GAME/TestGame.exe")
assert_contains "xrandr-second-column-hz" "$out" "-W 1920 -H 1080 -r 116"

# Core limit preserved by default; clamped with --no-coredump
cat >"$MOCK_BIN/gamescope" <<'EOF'
#!/usr/bin/env bash
ulimit -c
EOF
chmod +x "$MOCK_BIN/gamescope"
_prev_ulim=$(bash -c 'ulimit -c')
out=$(run_cg "$SCRIPT" --res=1920x1080 --fps=60 --no-game-performance -- "$FAKE_GAME/TestGame.exe")
assert_eq "coredump-preserved-default" "$out" "$_prev_ulim"
out=$(run_cg "$SCRIPT" --res=1920x1080 --fps=60 --no-game-performance --no-coredump -- "$FAKE_GAME/TestGame.exe")
assert_eq "coredump-clamped-optin" "$out" "0"

# 15. v3.2.2: test the actual argv and environment as well as formatted previews.
audit_dir="$TMP_ROOT/audit game"
mkdir -p "$audit_dir/sub"
game="$audit_dir/Audit.exe"
touch "$game" "$audit_dir/sub/Game.exe"
audit_conf="$FAKE_HOME/.config/cachy-game/games.conf"
echo '* fps=158 fsr4=on' >"$audit_conf"
preview() {
    run_cg "$SCRIPT" --dry-run --no-game-performance --res=2560x1440 "$@"
}
out=$(preview --env=PROTON_FSR4_UPGRADE=4.1.1 -- "$game")
assert_contains "cli-env-over-star" "$out" 'PROTON_FSR4_UPGRADE=4.1.1'
out=$(preview --fsr4=4.1.1 -- "$game")
assert_contains "cli-flag-over-star" "$out" 'PROTON_FSR4_UPGRADE=4.1.1'
out=$(preview --env=PROTON_FSR4_UPGRADE=1 --fsr4=off -- "$game")
assert_contains "explicit-off-wins-tie" "$out" 'PROTON_FSR4_UPGRADE=0'
for opt in -w --wait -fw; do
    out=$(preview -- setsid "$opt" gamescope -- /bin/true)
    assert_eq "setsid-$opt" "$out" "setsid $opt gamescope -- /bin/true"
done
out=$(preview -- env -u LANG gamescope -- /bin/true)
assert_eq "env-unset" "$out" 'env -u LANG gamescope -- /bin/true'
out=$(preview -- reaper SteamLaunch AppId=42 -- steam-launch-wrapper -- gamescope -- /bin/true)
assert_eq "steam-prefix" "$out" 'reaper SteamLaunch AppId=42 -- steam-launch-wrapper -- gamescope -- /bin/true'
out=$(run_cg "$SCRIPT" --no-game-performance --no-gamescope --hud=off -- mangohud --dlsym /usr/bin/printf '%s' 'a b')
assert_eq "strip-dlsym" "$out" "a b"
out=$(preview -- env MANGOHUD=1 LANG=C /bin/true)
assert_not_contains "inline-hud" "$out" 'MANGOHUD=1'
assert_contains "keep-other-env" "$out" 'env LANG=C /bin/true'
out=$(preview -- /usr/bin/printf '%s' "$game")
assert_not_contains "native-exe-argument" "$out" 'PROTON_'
out=$(preview --gamescope-args='-r 60 -o 30 --nested-refresh=80 -o20 --sharpness 3' -- "$game")
assert_contains "managed-rate" "$out" '-r 158 -o 60'
assert_not_contains "no-second-rate" "$out" '-r 60'
assert_not_contains "no-second-idle" "$out" '-o 30'
assert_not_contains "no-long-rate" "$out" '--nested-refresh'
assert_not_contains "no-inline-rate" "$out" '-o20'
assert_contains "keep-unmanaged" "$out" '--sharpness 3'
out=$(preview --adaptive-sync=off --gamescope-args=--adaptive-sync -- "$game")
assert_not_contains "explicit-no-vrr" "$out" '--adaptive-sync'
out=$(preview --gamescope-args='-W 800 -H600 --nested-height=400 --nested-width 640' -- env -- MANGOHUD=1 /bin/true)
assert_not_contains "env-after-separator" "$out" 'MANGOHUD=1'
assert_not_contains "managed-width" "$out" '-W 800'
assert_not_contains "managed-height" "$out" '-H600'
assert_not_contains "managed-render" "$out" '--nested-'
assert_fails "missing-extra-rate" preview --gamescope-args=-r -- "$game"
for dll in dxgi winmm version dbghelp d3d12 wininet winhttp; do
    touch "$audit_dir/${dll^^}.DlL"
    out=$(preview -- "$game")
    assert_contains "mixed-case-$dll" "$out" "WINEDLLOVERRIDES=\"${dll}=n,b\""
    rm -f "$audit_dir/${dll^^}.DlL"
done
touch -d @1700000000.1 "$audit_dir/dxgi.dll"
touch -d @1700000000.9 "$audit_dir/winmm.dll"
out=$(preview -- "$game")
assert_contains "fractional-mtime" "$out" 'WINEDLLOVERRIDES="winmm=n,b"'
touch -d @1700000002 "$audit_dir/dxgi.dll"
out=$(preview -- "$game")
assert_contains "whole-second-mtime" "$out" 'WINEDLLOVERRIDES="dxgi=n,b"'
out=$(preview --env=PROTON_FSR4_UPGRADE=1 -- "$game")
assert_contains "proxy-over-env" "$out" 'PROTON_FSR4_UPGRADE=0'
out=$(preview --fsr4=force -- "$game" 2>/dev/null)
assert_contains "force-proxy" "$out" 'PROTON_FSR4_UPGRADE=1'
out=$(preview --proxy=off -- "$game")
assert_contains "proxy-off" "$out" 'PROTON_FSR4_UPGRADE=1'
touch -d @1600000000 "$audit_dir/sub/version.dll"
out=$(run_cg env STEAM_COMPAT_INSTALL_PATH="$audit_dir" "$SCRIPT" --dry-run --res=2560x1440 -- "$audit_dir/sub/Game.exe")
assert_contains "directory-priority" "$out" 'WINEDLLOVERRIDES="version=n,b"'
echo 'audit env=PROTON_FSR4_UPGRADE=4.1.2' >>"$audit_conf"
out=$(preview --proxy=off -- "$game")
assert_contains "specific-env-over-global" "$out" 'PROTON_FSR4_UPGRADE=4.1.2'
out=$(run_cg env CACHY_FSR4=4.1.3 "$SCRIPT" --proxy=off --dry-run --res=2560x1440 -- "$game")
assert_contains "cachy-over-specific-env" "$out" 'PROTON_FSR4_UPGRADE=4.1.3'
out=$(run_cg env CACHY_FSR4=4.1.3 "$SCRIPT" --proxy=off --env=PROTON_FSR4_UPGRADE=4.1.4 --dry-run --res=2560x1440 -- "$game")
assert_contains "cli-env-over-cachy" "$out" 'PROTON_FSR4_UPGRADE=4.1.4'

printf 'Tests complete: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
