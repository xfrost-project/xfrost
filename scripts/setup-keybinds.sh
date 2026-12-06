#!/usr/bin/env bash
#
# Install the xfrost keyboard shortcuts in XFCE via xfconf-query.
# Idempotent: only the listed keys are written. The previous shortcut dump is
# backed up to the xfrost state directory first.
set -euo pipefail

SELF_DIR="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)"
LIB=""
for candidate in "${XDG_CONFIG_HOME:-$HOME/.config}/xfrost/scripts/lib.sh" \
    "${SELF_DIR}/lib.sh"; do
    if [[ -f "$candidate" ]]; then
        LIB="$candidate"
        break
    fi
done
[[ -n "$LIB" ]] || {
    printf 'xfrost: cannot locate scripts/lib.sh\n' >&2
    exit 1
}
# shellcheck disable=SC1090
source "$LIB"

usage() {
    cat <<'EOF'
Usage: setup-keybinds.sh

Installs these XFCE shortcuts (Super = Windows key):
  <Super>t         xfrost-theme next
  <Super>w         xfrost-wall next
  <Super><Shift>w  xfrost-wall random
  <Super>d         rofi -show drun
  <Super>Return    exo-open --launch TerminalEmulator
  <Super>b         xfrost-bar toggle
  <Super><Shift>r  xfrost-picom restart

Existing XFCE keyboard shortcuts are backed up before changes.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi
(($# == 0)) || die "setup-keybinds.sh takes no arguments (see --help)"

if [[ "${XFROST_SKIP_LIVE:-0}" == "1" ]]; then
    log_warn "live apply disabled (XFROST_SKIP_LIVE=1); skipping keybind setup"
    exit 0
fi

if ! is_x11; then
    log_warn "not an X11 session; skipping keybind setup"
    exit 0
fi

if ! have_cmd xfconf-query; then
    log_warn "xfconf-query not found; skipping keybind setup (install xfconf first)"
    exit 0
fi

backup_dir="$(xfrost_state_dir)/backups/keybinds-$(date +%Y%m%d-%H%M%S)"
ensure_dir "$backup_dir"
if xfconf-query -c xfce4-keyboard-shortcuts -l -v >"${backup_dir}/xfce4-keyboard-shortcuts.txt" 2>/dev/null; then
    log_info "backed up current shortcuts to ${backup_dir}/xfce4-keyboard-shortcuts.txt"
else
    rm -f -- "${backup_dir}/xfce4-keyboard-shortcuts.txt"
    log_warn "could not read existing shortcuts; continuing without a shortcut backup"
fi

set_binding() {
    local key="$1"
    local command="$2"
    local property="/commands/custom/${key}"

    if xfconf_set xfce4-keyboard-shortcuts "$property" "$command" string; then
        log_success "bound ${key} -> ${command}"
    else
        log_error "failed to bind ${key} -> ${command}"
        return 1
    fi

    # XFWM4 keeps its own window-manager shortcuts in a separate channel.
    # Warn about a conflicting binding instead of silently deleting it.
    local wm_binding
    wm_binding="$(xfconf-query -c xfce4-keyboard-shortcuts -p "/xfwm4/custom/${key}" 2>/dev/null || true)"
    if [[ -n "$wm_binding" ]]; then
        log_warn "XFWM4 already uses ${key} for '${wm_binding}'; remove it in Settings > Keyboard > Application Shortcuts if the binding does not fire"
    fi
}

failed=0
set_binding '<Super>t' "${HOME}/.local/bin/xfrost-theme next" || failed=1
set_binding '<Super>w' "${HOME}/.local/bin/xfrost-wall next" || failed=1
set_binding '<Super><Shift>w' "${HOME}/.local/bin/xfrost-wall random" || failed=1
set_binding '<Super>d' "rofi -show drun" || failed=1
set_binding '<Super>Return' "exo-open --launch TerminalEmulator" || failed=1
set_binding '<Super>b' "${HOME}/.local/bin/xfrost-bar toggle" || failed=1
set_binding '<Super><Shift>r' "${HOME}/.local/bin/xfrost-picom restart" || failed=1

printf '\n'
log_info "keyboard shortcuts use ~/.local/bin/xfrost-* paths expanded at install time"
((failed == 0)) || die "$failed shortcut(s) could not be set; check that xfconf-query works in this session"
log_success "keybinds installed"
