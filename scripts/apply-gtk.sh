#!/usr/bin/env bash
#
# Apply GTK theme, icon and font settings live, and merge a managed block
# into the user's GTK config files (with backups).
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
Usage: apply-gtk.sh [options]

Applies the GTK theme, icons, cursor and fonts. Values default to the
environment exported by `xfrost-theme` (GTK_THEME, ICON_THEME, ...).

Options:
  --theme NAME     GTK theme name
  --icons NAME     Icon theme name
  --cursor NAME    Cursor theme name
  --font NAME      UI font, e.g. "Sans 10"
  --mono NAME      Monospace font, e.g. "Monospace 10"
  -h, --help       Show this help
EOF
}

gtk_theme="${GTK_THEME:-Adwaita-dark}"
icon_theme="${ICON_THEME:-Adwaita}"
cursor_theme="${CURSOR_THEME:-Adwaita}"
font_name="${FONT_NAME:-Sans 10}"
mono_font="${MONOSPACE_FONT:-Monospace 10}"

while (($# > 0)); do
    case "$1" in
        --theme) gtk_theme="${2:?--theme needs a value}"; shift 2 ;;
        --icons) icon_theme="${2:?--icons needs a value}"; shift 2 ;;
        --cursor) cursor_theme="${2:?--cursor needs a value}"; shift 2 ;;
        --font) font_name="${2:?--font needs a value}"; shift 2 ;;
        --mono) mono_font="${2:?--mono needs a value}"; shift 2 ;;
        -h | --help) usage; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
done

# Warn (but do not fail) when a theme is not where GTK looks for it.
theme_installed() {
    local name="$1"
    [[ -d "/usr/share/themes/$name" || -d "${HOME}/.themes/$name" ||
        -d "${HOME}/.local/share/themes/$name" ]]
}
if ! theme_installed "$gtk_theme"; then
    log_warn "GTK theme '$gtk_theme' was not found in the usual theme directories; the setting is still applied"
fi

# ---------------------------------------------------------------------------
# Live XSETTINGS via xfconf
# ---------------------------------------------------------------------------
if [[ "${XFROST_SKIP_LIVE:-0}" == "1" ]]; then
    log_info "live apply disabled (XFROST_SKIP_LIVE=1); skipping xsettings updates"
elif ! is_x11; then
    log_warn "not an X11 session; skipping live xsettings updates"
elif ! have_cmd xfconf-query; then
    log_warn "xfconf-query not found; skipping live xsettings updates"
else
    xfconf_set xsettings /Net/ThemeName "$gtk_theme" string || log_warn "could not set /Net/ThemeName"
    xfconf_set xsettings /Net/IconThemeName "$icon_theme" string || log_warn "could not set /Net/IconThemeName"
    xfconf_set xsettings /Gtk/CursorThemeName "$cursor_theme" string || log_warn "could not set /Gtk/CursorThemeName"
    xfconf_set xsettings /Gtk/FontName "$font_name" string || log_warn "could not set /Gtk/FontName"
    xfconf_set xsettings /Gtk/MonospaceFontName "$mono_font" string || log_warn "could not set /Gtk/MonospaceFontName"
    log_success "live GTK settings updated via xfconf"
fi

# ---------------------------------------------------------------------------
# GTK3 settings.ini (managed block, preserves unrelated settings)
# ---------------------------------------------------------------------------
settings_file="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini"
begin_marker='# >>> xfrost managed block (do not edit) >>>'
end_marker='# <<< xfrost managed block <<<'

block="$(mktemp)"
clean="$(mktemp)"
merged="$(mktemp)"
trap 'rm -f -- "$block" "$clean" "$merged"' EXIT

{
    printf '%s\n' "$begin_marker"
    printf 'gtk-theme-name=%s\n' "$gtk_theme"
    printf 'gtk-icon-theme-name=%s\n' "$icon_theme"
    printf 'gtk-cursor-theme-name=%s\n' "$cursor_theme"
    printf 'gtk-font-name=%s\n' "$font_name"
    printf 'gtk-application-prefer-dark-theme=1\n'
    printf '%s\n' "$end_marker"
} >"$block"

if [[ -f "$settings_file" ]]; then
    # Drop a previous managed block, keeping everything else.
    awk -v b="$begin_marker" -v e="$end_marker" '
        $0 == b { skip = 1; next }
        $0 == e { skip = 0; next }
        !skip { print }
    ' "$settings_file" >"$clean"

    # Insert the block at the end of the [Settings] section so it wins over
    # any duplicate keys the user may have above it.
    awk -v blockfile="$block" '
        function emit(    line) {
            while ((getline line < blockfile) > 0) print line
            close(blockfile)
            inserted = 1
        }
        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
            if (in_settings && !inserted) emit()
            in_settings = ($0 ~ /^[[:space:]]*\[Settings\][[:space:]]*$/)
            print
            next
        }
        { print }
        END {
            if (!inserted) {
                if (!in_settings) { print ""; print "[Settings]" }
                emit()
            }
        }
    ' "$clean" >"$merged"
else
    {
        printf '[Settings]\n'
        cat "$block"
    } >"$merged"
fi

xfrost_write_if_changed "$settings_file" "$merged"

# ---------------------------------------------------------------------------
# GTK2 ~/.gtkrc-2.0 (only when the file already exists; backed up)
# ---------------------------------------------------------------------------
gtk2_file="${HOME}/.gtkrc-2.0"
if [[ -f "$gtk2_file" ]]; then
    gtk2_clean="$(mktemp)"
    gtk2_merged="$(mktemp)"
    {
        printf '%s\n' "$begin_marker"
        printf 'gtk-theme-name="%s"\n' "$gtk_theme"
        printf 'gtk-icon-theme-name="%s"\n' "$icon_theme"
        printf 'gtk-cursor-theme-name="%s"\n' "$cursor_theme"
        printf 'gtk-font-name="%s"\n' "$font_name"
        printf '%s\n' "$end_marker"
    } >"$block"

    awk -v b="$begin_marker" -v e="$end_marker" '
        $0 == b { skip = 1; next }
        $0 == e { skip = 0; next }
        !skip { print }
    ' "$gtk2_file" >"$gtk2_clean"

    {
        cat "$gtk2_clean"
        printf '\n'
        cat "$block"
    } >"$gtk2_merged"

    xfrost_write_if_changed "$gtk2_file" "$gtk2_merged"
    rm -f -- "$gtk2_clean"
fi

printf '\n'
log_success "GTK settings: theme=$gtk_theme icons=$icon_theme cursor=$cursor_theme font='$font_name'"
log_info "settings file: $settings_file"
