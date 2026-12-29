#!/usr/bin/env bash
# tanit: Caelestia + extras: KuroCat, Mirror Observatory, offline voice typing, wallpapers, media GIF.
# Usage: ./install.sh [--nvidia] [--no-voice] [--model tiny|base|small|medium|large-v3-turbo]
set -euo pipefail

DOTS="$(cd -- "$(dirname -- "$0")" && pwd)"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}/dots"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/dots"
BACKUP="$STATE/backup-$(date +%Y%m%d-%H%M%S)"
WALLS="${XDG_PICTURES_DIR:-$HOME/Pictures}/Wallpapers"
SHELL_SRC=/etc/xdg/quickshell/caelestia
ADDON_REPO=https://github.com/DevMagician543/caelestia-voice-typing
ADDON_REV=d3f6f5d          # voice-typing add-on commit the patches were written against
TESTED_SHELL=2.6.0         # caelestia-shell version the patches were tested on

NVIDIA=0 VOICE=1 MODEL=""
while (($#)); do
    case $1 in
        --nvidia) NVIDIA=1 ;;
        --no-voice) VOICE=0 ;;
        --model) MODEL=${2:?--model needs a name}; shift ;;
        -h|--help) sed -n '2,3p' "$0" | sed 's/^# //'; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

say()  { printf '\e[1;35m::\e[0m %s\n' "$*"; }
warn() { printf '\e[1;33m!!\e[0m %s\n' "$*" >&2; }
die()  { printf '\e[1;31mxx\e[0m %s\n' "$*" >&2; exit 1; }
backup() { [[ -e $1 ]] || return 0; mkdir -p "$BACKUP/$(dirname "${1#/}")"; cp -a "$1" "$BACKUP/${1#/}"; }
put() { backup "$2"; mkdir -p "$(dirname "$2")"; cp -a "$1" "$2"; }

[[ -f /etc/arch-release ]] || die "Arch-based distros only."
((EUID != 0)) || die "Run as your normal user, not root."

# --- AUR helper -------------------------------------------------------------
AUR=""
for h in paru yay; do command -v $h >/dev/null && { AUR=$h; break; }; done
if [[ -z $AUR ]]; then
    say "No AUR helper found, installing yay-bin"
    sudo pacman -S --needed --noconfirm base-devel git
    tmp=$(mktemp -d); git clone -q https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    (cd "$tmp/yay-bin" && makepkg -si --noconfirm); rm -rf "$tmp"; AUR=yay
fi
aur() {   # install only what is missing, so re-runs never need sudo
    local missing; missing=$(pacman -T "$@" || true)
    [[ -z $missing ]] || $AUR -S --needed --noconfirm $missing
}

# --- 1. Caelestia ------------------------------------------------------------
if ! command -v caelestia >/dev/null; then
    say "Installing caelestia-cli"; aur caelestia-cli
fi
if [[ ! -f $SHELL_SRC/shell.qml || ! -f $CONF/hypr/hyprland.lua ]]; then
    say "Running caelestia install (Caelestia's own installer)"
    caelestia install
fi
# Don't trust the installer to provide the shell: some caelestia-cli builds skip it
# (e.g. "Manual shell marker present - skipping pkgit"). tanit needs the AUR package,
# which installs to /etc/xdg/quickshell/caelestia.
if [[ ! -f $SHELL_SRC/shell.qml ]]; then
    say "Caelestia shell missing after caelestia install, installing caelestia-shell"
    aur caelestia-shell
fi
[[ -f $SHELL_SRC/shell.qml ]] || die "Caelestia shell still not found at $SHELL_SRC. Run: $AUR -S caelestia-shell, then re-run ./install.sh"
ver=$(pacman -Q caelestia-shell 2>/dev/null | awk '{print $2}' | cut -d- -f1)
[[ $ver == "$TESTED_SHELL" ]] || warn "caelestia-shell $ver is untested (tested: $TESTED_SHELL). Voice typing patches may not apply."

# --- 2. Packages -------------------------------------------------------------
say "Installing packages"
pkgs=(kurocat-bin python)
((VOICE)) && pkgs+=(uv git util-linux pipewire wayland libxkbcommon pkgconf gcc)
aur "${pkgs[@]}"

# --- 3. Wallpapers + media GIF ----------------------------------------------
say "Wallpapers -> $WALLS"
mkdir -p "$WALLS"; cp -n "$DOTS"/assets/wallpapers/* "$WALLS"/
mkdir -p "$DATA/gifs"; cp "$DOTS/assets/gifs/angeldustcat.gif" "$DATA/gifs/"

say "Pointing the dashboard media GIF and session GIF in shell.json"
mkdir -p "$CONF/caelestia"; backup "$CONF/caelestia/shell.json"
python3 - "$CONF/caelestia/shell.json" "$DATA/gifs/angeldustcat.gif" "$SHELL_SRC/assets/kurukuru.gif" <<'PY'
import json, os, sys
path, media, session = sys.argv[1:]
cfg = json.load(open(path)) if os.path.exists(path) else {}
cfg.setdefault("paths", {}).update(mediaGif=media, sessionGif=session)
json.dump(cfg, open(path, "w"), indent=4); open(path, "a").write("\n")
PY

# --- 4. KuroCat --------------------------------------------------------------
say "KuroCat config + autostart"
put "$DOTS/kurocat/config.ini" "$CONF/kurocat/config.ini"
mkdir -p "$CONF/kurocat/keyboards"; cp "$DOTS"/kurocat/keyboards/*.kurokb "$CONF/kurocat/keyboards/"
put "$DOTS/kurocat/kurocat.desktop" "$CONF/autostart/kurocat.desktop"
mkdir -p "$HOME/.local/bin"; put "$DOTS/bin/kurocat-toggle" "$HOME/.local/bin/kurocat-toggle"; chmod +x "$HOME/.local/bin/kurocat-toggle"

# --- 5. Hyprland hook (Super+K, KuroCat rules, optional NVIDIA tweaks) -------
say "Hyprland user hook"
put "$DOTS/hypr/dots.lua" "$CONF/caelestia/dots.lua"
if ((NVIDIA)); then put "$DOTS/hypr/dots-nvidia.lua" "$CONF/caelestia/dots-nvidia.lua"; fi
user="$CONF/caelestia/hypr-user.lua"
# Lua searches ~/.config/hypr before ~/.config/caelestia, so a stray copy there
# silently shadows Caelestia's real user hooks (and these dots never load).
for stray in hypr-user.lua hypr-vars.lua; do
    if [[ -f $CONF/hypr/$stray ]]; then
        warn "Moving stray $CONF/hypr/$stray (it hides ~/.config/caelestia/$stray) to the backup folder"
        backup "$CONF/hypr/$stray"; rm -f "$CONF/hypr/$stray"
    fi
done
[[ -f $user ]] || echo "" > "$user"
grep -q 'require("dots")' "$user" || { backup "$user"; printf '\nrequire("dots")\n' >> "$user"; }
if command -v luac >/dev/null && ! luac -p "$user" 2>/dev/null; then
    warn "$user has a Lua syntax error, so Hyprland skips it (and these dots). Fix it, e.g. old hyprlang lines like 'monitor=...'."
fi

# --- 6. Mirror Observatory ---------------------------------------------------
say "Mirror Observatory (run: mirror-observatory)"
mkdir -p "$CONF/quickshell/mirror-observatory/scripts" "$HOME/.local/bin"
put "$DOTS/mirror-observatory/shell.qml" "$CONF/quickshell/mirror-observatory/shell.qml"
put "$DOTS/mirror-observatory/scripts/probe.py" "$CONF/quickshell/mirror-observatory/scripts/probe.py"
put "$DOTS/bin/mirror-observatory" "$HOME/.local/bin/mirror-observatory"
chmod +x "$HOME/.local/bin/mirror-observatory" "$CONF/quickshell/mirror-observatory/scripts/probe.py"

# --- 7. Voice typing ---------------------------------------------------------
if ((VOICE)); then
    say "Voice typing (add-on $ADDON_REV + stock-Caelestia port)"
    VT="$DATA/voice-typing"; mkdir -p "$VT"
    cp "$DOTS"/voice-typing/{apply.sh,auto-apply.sh} "$VT/"; chmod +x "$VT"/*.sh
    rm -rf "$VT/addon"; git clone -q "$ADDON_REPO" "$VT/addon"
    git -C "$VT/addon" checkout -q "$ADDON_REV"
    rm -rf "$VT/addon"/{.git,modules/nexus,install.py,docs}
    [[ -f $CONF/caelestia/voice-typing.json ]] || cp "$DOTS/voice-typing/voice-typing.json" "$CONF/caelestia/"

    # Pick a model the machine can run.
    if [[ -z $MODEL ]]; then
        if command -v nvidia-smi >/dev/null && nvidia-smi -L >/dev/null 2>&1; then MODEL=large-v3-turbo; else MODEL=small; fi
    fi
    python3 - "$CONF/caelestia/voice-typing.json" "$MODEL" <<'PY'
import json, sys
p, m = sys.argv[1:]; c = json.load(open(p)); c["model"] = m
json.dump(c, open(p, "w"), indent=4); open(p, "a").write("\n")
PY

    "$VT/apply.sh"
    say "Downloading speech model: $MODEL (large-v3-turbo is ~1.6 GB)"
    (cd "$CONF/quickshell/caelestia" && bash scripts/voice-typing/setup.sh "$MODEL")

    mkdir -p "$CONF/systemd/user"
    cp "$DOTS"/voice-typing/systemd/caelestia-voice-typing.{path,service} "$CONF/systemd/user/"
    systemctl --user daemon-reload
    systemctl --user enable caelestia-voice-typing.path caelestia-voice-typing.service >/dev/null
    systemctl --user start caelestia-voice-typing.path
fi

# --- 8. Reload ---------------------------------------------------------------
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    say "Reloading Hyprland and restarting the shell"
    hyprctl reload >/dev/null || true
    qs kill -c caelestia >/dev/null 2>&1 || true
    sleep 1; hyprctl eval 'hl.dispatch(hl.dsp.exec_cmd("caelestia shell start -d"))' >/dev/null
    hyprctl eval "hl.dispatch(hl.dsp.exec_cmd(\"$HOME/.local/bin/kurocat-toggle --start\"))" >/dev/null || true
else
    say "Not inside Hyprland: log into Hyprland to see everything."
fi

[[ -d $BACKUP ]] && say "Replaced files were backed up to $BACKUP"
say "Done. Super+K toggles KuroCat, Ctrl+Super+V dictates, 'mirror-observatory' opens the mirror widget."
