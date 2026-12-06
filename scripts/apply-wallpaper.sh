#!/usr/bin/env bash
#
# Apply a wallpaper from a URL or a local path.
#
# With no argument, uses the wallpaper of the active theme (XFROST_THEME_DIR
# is exported by xfrost-theme) or the installed theme's wallpaper.txt.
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
Usage: apply-wallpaper.sh [--force] [URL|PATH]

Applies a wallpaper on XFCE across all monitors/workspaces, downloading URLs
into the xfrost cache. Without an argument the active theme's wallpaper is
used.

Options:
  --force   Re-download the URL even if it is already cached
EOF
}

force=0
target=""
while (($# > 0)); do
    case "$1" in
        --force) force=1; shift ;;
        -h | --help) usage; exit 0 ;;
        --*) die "unknown option: $1 (see --help)" ;;
        *)
            [[ -z "$target" ]] || die "only one wallpaper argument is supported"
            target="$1"
            shift
            ;;
    esac
done

# Resolve from the theme when no explicit target was given.
if [[ -z "$target" ]]; then
    theme_dir="${XFROST_THEME_DIR:-}"
    if [[ -z "$theme_dir" ]]; then
        current_theme_file="$(xfrost_state_dir)/current-theme"
        if [[ -f "$current_theme_file" ]]; then
            current_theme="$(tr -d '[:space:]' <"$current_theme_file")"
            if [[ -n "$current_theme" ]]; then
                theme_dir="$(xfrost_themes_dir)/$current_theme"
            fi
        fi
    fi
    if [[ -n "$theme_dir" && -f "$theme_dir/wallpaper.txt" ]]; then
        target="$(read_first_line "$theme_dir/wallpaper.txt")" || target=""
    fi
fi

[[ -n "$target" ]] || die "no wallpaper given and no theme wallpaper found; run 'xfrost-wall apply <url-or-path>'"

# Download URLs to a deterministic cache filename.
if [[ "$target" =~ ^https?:// ]]; then
    cache_file="$(xfrost_cache_dir)/wallpapers/$(wallpaper_cache_filename "$target")"
    download_file "$target" "$cache_file" "$force"
    resolved="$cache_file"
else
    [[ -f "$target" ]] || die "wallpaper file not found: $target"
    resolved="$(readlink -f -- "$target")"
fi

[[ -s "$resolved" ]] || die "wallpaper file is missing or empty: $resolved"

set_xfce_wallpaper "$resolved"

ensure_dir "$(xfrost_state_dir)"
printf '%s\n' "$resolved" >"$(xfrost_state_dir)/current-wallpaper"
log_success "current wallpaper: $resolved"
