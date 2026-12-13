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

# 6. vkPost integration (app-only after gamescope, per-game config, cachy-wayland, disable)
mkdir -p "$FAKE_HOME/.config/vkPost"
printf 'effects = deband:cas\ncasSharpness = 0.6\n' >"$FAKE_HOME/.config/vkPost/vkPost.conf"

# 6a. --vkpost inside gamescope places ENABLE_VKPOST AFTER `gamescope --` (never before)
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --vkpost -- "$FAKE_GAME/TestGame.exe")
assert_contains "vkpost-after-gs" "$out" "-- env ENABLE_VKPOST=1 VKPOST_CONFIG_FILE=$FAKE_HOME/.config/vkPost/vkPost.conf"
assert_not_contains "vkpost-not-before-gs" "${out%%gamescope*}" "ENABLE_VKPOST"

# 6b. --vkpost + --gl=zink merge into a single `env` invocation after `gamescope --`
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --gl=zink --vkpost -- "$FAKE_GAME/TestGame.exe")
assert_contains "vkpost-zink-single-env" "$out" "-- env MESA_LOADER_DRIVER_OVERRIDE=zink ENABLE_VKPOST=1 VKPOST_CONFIG_FILE=$FAKE_HOME/.config/vkPost/vkPost.conf"

# 6c. Per-game <gamedir>/vkPost.conf takes priority over ~/.config/vkPost/vkPost.conf
d_vp="$TMP_ROOT/vkpost-game"
mkdir -p "$d_vp"
: >"$d_vp/Game.exe"
printf 'effects = cas\n' >"$d_vp/vkPost.conf"
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --vkpost -- "$d_vp/Game.exe")
assert_contains "vkpost-per-game-conf" "$out" "VKPOST_CONFIG_FILE=$d_vp/vkPost.conf"

# 6d. Explicit --vkpost=~/custom.conf expands tilde
printf 'effects = dls\n' >"$FAKE_HOME/custom-vkpost.conf"
out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --vkpost=~/custom-vkpost.conf -- "$FAKE_GAME/TestGame.exe")
assert_contains "vkpost-tilde-conf" "$out" "VKPOST_CONFIG_FILE=$FAKE_HOME/custom-vkpost.conf"

# 6e. --vkpost under cachy-wayland (no gamescope) exports directly
out=$(run_cg "$MOCK_BIN/cachy-wayland" --dry-run --vkpost -- "$FAKE_GAME/TestGame.exe")
assert_contains "vkpost-wayland-enable" "$out" "ENABLE_VKPOST=1"
assert_contains "vkpost-wayland-conf" "$out" "VKPOST_CONFIG_FILE=$FAKE_HOME/.config/vkPost/vkPost.conf"

# 6f. --no-vkpost exports DISABLE_VKPOST=1 and unsets inherited ENABLE_VKPOST
out=$(run_cg env ENABLE_VKPOST=1 "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --no-vkpost -- "$FAKE_GAME/TestGame.exe")
assert_contains "vkpost-disable-env" "$out" "DISABLE_VKPOST=1"
assert_not_contains "vkpost-disable-no-enable" "$out" "ENABLE_VKPOST=1"

# 7. Native Linux binary fixture (for Wayland SDL2/SDL3 and Proton-skip checks)
d_nat="$TMP_ROOT/native-game"
mkdir -p "$d_nat"
printf '#!/usr/bin/env bash\nexit 0\n' >"$d_nat/native_bin"
chmod +x "$d_nat/native_bin"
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
*         res=1920x1080 fps=120 unfocused-fps=30 vkpost=on
testgame  fps=90 hdr=on
EOF
out=$(run_cg "$SCRIPT" --dry-run -- "$FAKE_GAME/TestGame.exe")
assert_contains "conf-star-res" "$out" "-W 1920 -H 1080"
assert_contains "conf-spec-fps" "$out" "-r 90 -o 30"
assert_contains "conf-star-vkpost" "$out" "-- env ENABLE_VKPOST=1"
assert_contains "conf-spec-hdr" "$out" "--hdr-enabled"

out=$(run_cg "$SCRIPT" --dry-run --fps=75 --no-hdr --no-vkpost -- "$FAKE_GAME/TestGame.exe")
assert_contains "conf-cli-wins-fps" "$out" "-r 75"
assert_not_contains "conf-cli-wins-hdr" "$out" "--hdr-enabled"
assert_contains "conf-cli-wins-vkpost-off" "$out" "DISABLE_VKPOST=1"
assert_not_contains "conf-cli-wins-no-vkpost" "$out" "ENABLE_VKPOST=1"
rm -f "$FAKE_HOME/.config/cachy-game/games.conf"

# 11. Guard rails: MANGOHUD=1 unset with --mangoapp, nested gamescope skipped, ENV_BLOCK, zink placement
out=$(run_cg env MANGOHUD=1 "$SCRIPT" --dry-run --res=1920x1080 --fps=60 -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "guard-mangohud-env" "$out" "MANGOHUD=1"

out=$(run_cg env GAMESCOPE_WAYLAND_DISPLAY=gamescope-0 "$SCRIPT" --dry-run -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "guard-nested-gs" "$out" "gamescope"

out=$(run_cg "$SCRIPT" --dry-run --res=1920x1080 --fps=60 --env="WINEPREFIX=/tmp/bad TEST_OK=1" -- "$FAKE_GAME/TestGame.exe")
assert_not_contains "guard-env-block" "$out" "WINEPREFIX=/tmp/bad"
assert_contains "guard-env-allow" "$out" "TEST_OK=1"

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
assert_fails "err-removed-proxy-flag" run_cg "$SCRIPT" --dry-run --proxy=dxgi -- "$FAKE_GAME/TestGame.exe"

printf 'Tests complete: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
