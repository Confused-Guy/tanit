#!/usr/bin/env bash
# Re-applies the voice typing port after caelestia-shell updates.
# Triggered by caelestia-voice-typing.path (systemd --user) when
# /etc/xdg/quickshell/caelestia changes. Safe to run by hand too.
set -uo pipefail
HERE="$(cd -- "$(dirname -- "$0")" && pwd)"
SRC=/etc/xdg/quickshell/caelestia
DST=${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/caelestia
STAMP=$STATE/voice-typing-src.sha
RUN=${XDG_RUNTIME_DIR:-/run/user/$UID}
mkdir -p "$STATE"
pending=()
notify() { pending+=("$(printf '%q ' "$@")"); }
flush() {
    # Only notify once a notification server owns the D-Bus name; otherwise
    # D-Bus would auto-start dunst and it would steal notifications from Caelestia.
    for _ in $(seq 1 20); do
        busctl --user status org.freedesktop.Notifications >/dev/null 2>&1 && break; sleep 0.5
    done
    busctl --user status org.freedesktop.Notifications >/dev/null 2>&1 || return 0
    for n in "${pending[@]}"; do eval "notify-send -a 'Voice typing' $n" 2>/dev/null || true; done
}

# Let pacman finish the whole transaction first.
for _ in $(seq 1 300); do [[ -e /var/lib/pacman/db.lck ]] || break; sleep 2; done
sleep 3
[[ -f $SRC/shell.qml ]] || exit 0

hash=$(cd "$SRC" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
if [[ -f $STAMP && $(cat "$STAMP") == "$hash" && -f $DST/.voice-typing-managed ]]; then
    exit 0   # shell unchanged, nothing to do
fi

sig=""
for d in $(ls -t "$RUN/hypr" 2>/dev/null); do
    [[ -S $RUN/hypr/$d/.socket.sock ]] && { sig=$d; break; }
done
running=0
pgrep -u "$UID" -f '^(/usr/bin/)?qs -c caelestia' >/dev/null && running=1
(( running )) && qs kill -c caelestia >/dev/null 2>&1

if "$HERE/apply.sh"; then
    echo "$hash" > "$STAMP"
    notify "Re-applied after a Caelestia update" "Voice typing is still installed."
else
    [[ -f $DST/.voice-typing-managed ]] && rm -rf -- "$DST"
    notify -u critical "Voice typing broke after a Caelestia update" \
        "The patch no longer fits, so you're on stock Caelestia without voice typing. Run $HERE/apply.sh to see the error."
fi

if (( running )) && [[ -n $sig ]]; then
    HYPRLAND_INSTANCE_SIGNATURE=$sig XDG_RUNTIME_DIR=$RUN \
        hyprctl eval 'hl.dispatch(hl.dsp.exec_cmd("caelestia shell start -d"))' >/dev/null
fi
flush
