#!/usr/bin/env bash
#
# Launch the xfrost polybar on every connected monitor.
#
# This script is idempotent: it stops polybar instances previously started by
# xfrost (tracked in the state directory) before starting new ones. It does
# not touch unrelated polybar instances that xfrost did not launch.
set -euo pipefail

SELF_DIR="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)"

# Prefer the library installed next to this config, then the installed tree.
LIB=""
for candidate in "${SELF_DIR}/../../scripts/lib.sh" \
    "${XDG_CONFIG_HOME:-$HOME/.config}/xfrost/scripts/lib.sh"; do
    if [[ -f "$candidate" ]]; then
        LIB="$candidate"
        break
    fi
done
if [[ -z "$LIB" ]]; then
    printf 'xfrost: cannot locate scripts/lib.sh\n' >&2
    exit 1
fi
# shellcheck disable=SC1090
source "$LIB"

CONF="${SELF_DIR}/config.ini"
LOG_DIR="$(xfrost_log_dir)"
LOG_FILE="${LOG_DIR}/polybar.log"
STATE_DIR="$(xfrost_state_dir)"
PIDS_FILE="${STATE_DIR}/polybar.pids"

usage() {
    cat <<'EOF'
Usage: launch.sh

Starts the xfrost polybar (bar name "xfrost") on all connected monitors.
Existing xfrost-managed polybar instances are stopped first.
EOF
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    usage
    exit 0
fi

have_cmd polybar || die "polybar is not installed (sudo pacman -S polybar)"
[[ -f "$CONF" ]] || die "polybar config not found: $CONF"

ensure_dir "$LOG_DIR"
ensure_dir "$STATE_DIR"
: >"$LOG_FILE"

# Stop only the instances we started.
if [[ -f "$PIDS_FILE" ]]; then
    while IFS= read -r pid; do
        [[ "$pid" =~ ^[0-9]+$ ]] || continue
        if [[ "$(cat "/proc/${pid}/comm" 2>/dev/null || true)" == "polybar" ]]; then
            kill -TERM "$pid" 2>/dev/null || true
        fi
    done <"$PIDS_FILE"
    for _ in {1..30}; do
        alive=0
        while IFS= read -r pid; do
            [[ "$pid" =~ ^[0-9]+$ ]] || continue
            if kill -0 "$pid" 2>/dev/null; then
                alive=1
            fi
        done <"$PIDS_FILE"
        if ((alive == 0)); then
            break
        fi
        sleep 0.1
    done
    while IFS= read -r pid; do
        [[ "$pid" =~ ^[0-9]+$ ]] || continue
        if [[ "$(cat "/proc/${pid}/comm" 2>/dev/null || true)" == "polybar" ]]; then
            kill -KILL "$pid" 2>/dev/null || true
        fi
    done <"$PIDS_FILE"
fi
rm -f -- "$PIDS_FILE"

# Discover monitors. `polybar -m` prints "name: WxH+X+Y"; fall back to the
# first connected xrandr output, then to a single monitor-less bar.
mapfile -t monitors < <(polybar -m 2>/dev/null | cut -d: -f1)
if ((${#monitors[@]} == 0)) && have_cmd xrandr; then
    primary="$(xrandr --query 2>/dev/null | awk '/ connected/ {print $1; exit}')"
    if [[ -n "$primary" ]]; then
        monitors=("$primary")
    fi
fi

launch_bar() {
    local monitor="${1:-}"
    if [[ -n "$monitor" ]]; then
        MONITOR="$monitor" nohup polybar -c "$CONF" xfrost >>"$LOG_FILE" 2>&1 &
    else
        nohup polybar -c "$CONF" xfrost >>"$LOG_FILE" 2>&1 &
    fi
    printf '%s\n' "$!" >>"$PIDS_FILE"
}

if ((${#monitors[@]} == 0)); then
    log_warn "no monitors detected via polybar/xrandr; launching a single bar"
    launch_bar
else
    for monitor in "${monitors[@]}"; do
        [[ -n "$monitor" ]] || continue
        launch_bar "$monitor"
    done
fi

# Give polybar a moment to come up (or fail), then verify.
sleep 0.6
running=0
if [[ -f "$PIDS_FILE" ]]; then
    while IFS= read -r pid; do
        [[ "$pid" =~ ^[0-9]+$ ]] || continue
        if kill -0 "$pid" 2>/dev/null; then
            running=$((running + 1))
        fi
    done <"$PIDS_FILE"
fi

if ((running == 0)); then
    log_error "polybar failed to start; last log lines:"
    tail -n 20 "$LOG_FILE" >&2 || true
    die "polybar did not stay running (see $LOG_FILE)"
fi

log_success "polybar started on $running bar(s); log: $LOG_FILE"
