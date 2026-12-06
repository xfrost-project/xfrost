#!/usr/bin/env bash
#
# Apply the icon and cursor theme live. Missing themes are warnings only, so
# a theme switch never fails just because an optional icon pack is absent.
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
Usage: apply-icons.sh [--icons NAME] [--cursor NAME]

Applies the icon and cursor theme via xfconf. Defaults come from the
environment exported by `xfrost-theme` (ICON_THEME, CURSOR_THEME).
EOF
}

icon_theme="${ICON_THEME:-Papirus-Dark}"
cursor_theme="${CURSOR_THEME:-Adwaita}"

while (($# > 0)); do
    case "$1" in
        --icons) icon_theme="${2:?--icons needs a value}"; shift 2 ;;
        --cursor) cursor_theme="${2:?--cursor needs a value}"; shift 2 ;;
        -h | --help) usage; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
done

icon_exists() {
    local name="$1"
    [[ -d "/usr/share/icons/$name" || -d "${HOME}/.icons/$name" ||
        -d "${HOME}/.local/share/icons/$name" ]]
}

icon_missing=0
if ! icon_exists "$icon_theme"; then
    log_warn "icon theme '$icon_theme' is not installed; keeping the current icons (install papirus-icon-theme or pick another in themes/*/theme.env)"
    icon_missing=1
fi
if [[ -n "$cursor_theme" ]] && ! icon_exists "$cursor_theme"; then
    log_warn "cursor theme '$cursor_theme' is not installed; the setting is still applied"
fi

if [[ "${XFROST_SKIP_LIVE:-0}" == "1" ]]; then
    log_info "live apply disabled (XFROST_SKIP_LIVE=1); icon/cursor settings not changed"
    exit 0
fi

if ! is_x11; then
    log_warn "not an X11 session; skipping live icon/cursor updates"
    exit 0
fi

if ! have_cmd xfconf-query; then
    log_warn "xfconf-query not found; skipping live icon/cursor updates"
    exit 0
fi

if ((icon_missing == 0)); then
    xfconf_set xsettings /Net/IconThemeName "$icon_theme" string || log_warn "could not set /Net/IconThemeName"
else
    log_info "icon theme left unchanged because '$icon_theme' is not installed"
fi
if [[ -n "$cursor_theme" ]]; then
    xfconf_set xsettings /Gtk/CursorThemeName "$cursor_theme" string || log_warn "could not set /Gtk/CursorThemeName"
fi

log_success "icon theme set to '$icon_theme'${cursor_theme:+ (cursor: $cursor_theme)}"
