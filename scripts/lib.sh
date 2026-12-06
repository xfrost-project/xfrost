#!/usr/bin/env bash
# shellcheck shell=bash
#
# xfrost shared library.
#
# This file is sourced by the xfrost CLI tools, apply scripts and installer.
# It is intentionally side-effect free: it only defines functions and a few
# constants, so callers are free to enable their own strict-mode options.
#
# Path model
# ----------
# The project-managed tree (the "xfrost root") contains:
#
#   config/ themes/ assets/ scripts/ bin/
#
# When installed, the root is ${XDG_CONFIG_HOME:-$HOME/.config}/xfrost.
# When running from a git checkout, the root is the repository directory.
# Installed copies take precedence so the tools keep working after the
# checkout is moved or deleted.

# Absolute path of this library (resolves symlinks). Used to locate the
# repository when no installed copy exists.
XFROST_LIB_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
readonly XFROST_LIB_PATH

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    XFROST_C_RESET=$'\033[0m'
    XFROST_C_INFO=$'\033[1;34m'
    XFROST_C_OK=$'\033[1;32m'
    XFROST_C_WARN=$'\033[1;33m'
    XFROST_C_ERR=$'\033[1;31m'
    XFROST_C_DIM=$'\033[2m'
else
    XFROST_C_RESET=''
    XFROST_C_INFO=''
    XFROST_C_OK=''
    XFROST_C_WARN=''
    XFROST_C_ERR=''
    XFROST_C_DIM=''
fi
readonly XFROST_C_RESET XFROST_C_INFO XFROST_C_OK XFROST_C_WARN XFROST_C_ERR XFROST_C_DIM

log_info() {
    printf '%s %s\n' "${XFROST_C_INFO}[xfrost]${XFROST_C_RESET}" "$*" >&2
}

log_success() {
    printf '%s %s\n' "${XFROST_C_OK}[xfrost]${XFROST_C_RESET}" "$*" >&2
}

log_warn() {
    printf '%s %s\n' "${XFROST_C_WARN}[xfrost]${XFROST_C_RESET} warning: $*" >&2
}

log_error() {
    printf '%s %s\n' "${XFROST_C_ERR}[xfrost]${XFROST_C_RESET} error: $*" >&2
}

die() {
    log_error "$*"
    exit 1
}

# ---------------------------------------------------------------------------
# Command / path helpers
# ---------------------------------------------------------------------------
have_cmd() {
    command -v -- "$1" >/dev/null 2>&1
}

# Print the project-managed root directory.
xfrost_root_dir() {
    if [[ -n "${XFROST_ROOT:-}" ]]; then
        printf '%s\n' "${XFROST_ROOT%/}"
        return 0
    fi

    local installed="${XDG_CONFIG_HOME:-$HOME/.config}/xfrost"
    if [[ -d "$installed/config" && -d "$installed/themes" ]]; then
        printf '%s\n' "$installed"
        return 0
    fi

    # Fallback: the checkout containing this library (scripts/..).
    (cd -- "${XFROST_LIB_PATH%/*}/.." && pwd)
}

# Backwards-compatible alias used by some callers.
xfrost_repo_root() {
    xfrost_root_dir
}

xfrost_config_dir() {
    printf '%s/config\n' "$(xfrost_root_dir)"
}

xfrost_themes_dir() {
    printf '%s/themes\n' "$(xfrost_root_dir)"
}

xfrost_assets_dir() {
    printf '%s/assets\n' "$(xfrost_root_dir)"
}

xfrost_scripts_dir() {
    printf '%s/scripts\n' "$(xfrost_root_dir)"
}

xfrost_state_dir() {
    printf '%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}/xfrost"
}

xfrost_cache_dir() {
    printf '%s\n' "${XDG_CACHE_HOME:-$HOME/.cache}/xfrost"
}

xfrost_log_dir() {
    printf '%s/logs\n' "$(xfrost_state_dir)"
}

xfrost_runtime_dir() {
    printf '%s\n' "${XDG_RUNTIME_DIR:-/tmp}"
}

# Resolve a user-facing xfrost executable. Prefers ~/.local/bin, then the
# installed tree, then the current checkout. Prints nothing if not found.
xfrost_bin_path() {
    local name="$1"
    local candidate

    candidate="${HOME}/.local/bin/${name}"
    if [[ -x "$candidate" ]]; then
        printf '%s\n' "$candidate"
        return 0
    fi

    candidate="$(xfrost_root_dir)/bin/${name}"
    if [[ -x "$candidate" ]]; then
        printf '%s\n' "$candidate"
        return 0
    fi

    return 1
}

ensure_dir() {
    local dir="$1"
    [[ -d "$dir" ]] || mkdir -p -- "$dir"
}

# Copy an existing path into the backup directory and print the new location.
# Returns 0 (with no output) when the source does not exist.
backup_path() {
    local src="$1"
    [[ -e "$src" || -L "$src" ]] || return 0

    local stamp selection backup_root dest
    stamp="$(date +%Y%m%d-%H%M%S)"
    selection="$(date +%s%N)"
    backup_root="${XFROST_BACKUP_DIR:-$(xfrost_state_dir)/backups/${stamp}}"
    ensure_dir "$backup_root"

    dest="${backup_root}/$(basename -- "$src")"
    if [[ -e "$dest" || -L "$dest" ]]; then
        dest="${dest}.${selection}.$$"
    fi

    cp -a -- "$src" "$dest"
    printf '%s\n' "$dest"
}

# Write a generated text file if its content differs from $2 (a source file,
# usually from mktemp). Backs up the previous file first. The source file is
# always removed.
xfrost_write_if_changed() {
    local dest="$1"
    local source="$2"

    if [[ -f "$dest" ]] && cmp -s -- "$source" "$dest"; then
        rm -f -- "$source"
        log_info "no change: $dest"
        return 0
    fi

    if [[ -e "$dest" || -L "$dest" ]]; then
        local backup
        backup="$(backup_path "$dest")"
        log_info "backed up existing file to $backup"
    fi

    ensure_dir "$(dirname -- "$dest")"
    mv -f -- "$source" "$dest"
    log_success "wrote $dest"
}

# Kill a process recorded in a pidfile, optionally verifying /proc/<pid>/comm.
safe_kill_by_pidfile() {
    local pidfile="$1"
    local expected_comm="${2:-}"
    [[ -f "$pidfile" ]] || return 0

    local pid
    pid="$(tr -cd '0-9' <"$pidfile" || true)"
    if [[ -z "$pid" ]]; then
        rm -f -- "$pidfile"
        return 0
    fi

    if [[ -n "$expected_comm" ]]; then
        local comm
        comm="$(cat "/proc/${pid}/comm" 2>/dev/null || true)"
        if [[ "$comm" != "$expected_comm" ]]; then
            log_warn "pid $pid from $pidfile is '$comm', not '$expected_comm'; not killing it"
            rm -f -- "$pidfile"
            return 0
        fi
    fi

    if kill -0 "$pid" 2>/dev/null; then
        kill -TERM "$pid" 2>/dev/null || true
        local i
        for i in {1..50}; do
            kill -0 "$pid" 2>/dev/null || break
            sleep 0.1
        done
        if kill -0 "$pid" 2>/dev/null; then
            kill -KILL "$pid" 2>/dev/null || true
        fi
    fi

    rm -f -- "$pidfile"
}

# ---------------------------------------------------------------------------
# Session helpers
# ---------------------------------------------------------------------------
is_x11() {
    if [[ "${XDG_SESSION_TYPE:-}" == "wayland" ]]; then
        return 1
    fi
    [[ "${XDG_SESSION_TYPE:-}" == "x11" || -n "${DISPLAY:-}" ]]
}

require_x11() {
    if ! is_x11; then
        die "no X11 session detected (DISPLAY='${DISPLAY:-}', XDG_SESSION_TYPE='${XDG_SESSION_TYPE:-}'). xfrost targets XFCE on X11 only; log into an X11 session and retry."
    fi
}

# ---------------------------------------------------------------------------
# Xfconf helpers
# ---------------------------------------------------------------------------
# xfconf_set <channel> <property> <value> [type]
xfconf_set() {
    local channel="$1"
    local property="$2"
    local value="$3"
    local type="${4:-string}"

    have_cmd xfconf-query || return 1
    xfconf-query -c "$channel" -p "$property" --create -t "$type" -s "$value" >/dev/null
}

xfwm_compositing_set() {
    local value="$1"
    case "$value" in
        true | false) ;;
        *) die "xfwm_compositing_set expects true or false, got '$value'" ;;
    esac

    if ! have_cmd xfconf-query; then
        log_warn "xfconf-query not found; cannot set xfwm4 compositing to $value"
        return 1
    fi

    if ! xfconf-query -c xfwm4 -p /general/use_compositing --create -t bool -s "$value" >/dev/null 2>&1; then
        log_warn "could not set xfwm4 /general/use_compositing to $value"
        return 1
    fi
    return 0
}

xfwm_compositing_get() {
    have_cmd xfconf-query || return 1
    xfconf-query -c xfwm4 -p /general/use_compositing 2>/dev/null
}

# ---------------------------------------------------------------------------
# Theme-file parsing (safe: KEY=VALUE only, no command execution)
# ---------------------------------------------------------------------------
read_theme_env() {
    local file="$1"
    [[ -f "$file" ]] || die "theme file not found: $file"

    local -A allowed=(
        [THEME_NAME]=1 [GTK_THEME]=1 [ICON_THEME]=1 [CURSOR_THEME]=1
        [FONT_NAME]=1 [MONOSPACE_FONT]=1
        [BAR_BG]=1 [BAR_FG]=1 [BAR_ACCENT]=1 [BAR_ACCENT2]=1
        [BAR_MUTED]=1 [BAR_URGENT]=1
        [ROFI_BG]=1 [ROFI_FG]=1 [ROFI_ACCENT]=1 [ROFI_MUTED]=1
    )

    local line key value lineno=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        lineno=$((lineno + 1))
        line="${line%$'\r'}"

        # Skip blank lines and comments.
        if [[ -z "${line//[[:space:]]/}" ]]; then
            continue
        fi
        if [[ "$line" =~ ^[[:space:]]*# ]]; then
            continue
        fi

        # Reject anything that could be used to smuggle in shell code.
        if [[ "$line" == *'`'* || "$line" == *'$('* || "$line" == *';'* ||
            "$line" == *'$'* || "$line" == *'&'* || "$line" == *'|'* ||
            "$line" == *'<'* || "$line" == *'>'* ]]; then
            die "unsafe character in $file line $lineno"
        fi

        if [[ ! "$line" =~ ^([A-Z_][A-Z0-9_]*)=(.*)$ ]]; then
            die "invalid theme entry in $file line $lineno (expected KEY=VALUE)"
        fi
        key="${BASH_REMATCH[1]}"
        value="${BASH_REMATCH[2]}"

        if [[ -z "${allowed[$key]:-}" ]]; then
            die "unknown key '$key' in $file line $lineno"
        fi

        # Strip a single pair of surrounding double or single quotes.
        if [[ "$value" =~ ^\"(.*)\"$ ]]; then
            value="${BASH_REMATCH[1]}"
        elif [[ "$value" =~ ^\'(.*)\'$ ]]; then
            value="${BASH_REMATCH[1]}"
        fi

        # Values are names, fonts or #RRGGBB(AA) colors. Keep the charset tight.
        if [[ ! "$value" =~ ^[A-Za-z0-9#.,_:/+@\ -]*$ ]]; then
            die "disallowed value for '$key' in $file line $lineno"
        fi

        printf -v "$key" '%s' "$value"
        export "$key"
    done <"$file"
}

# First non-empty, non-comment line of a text file.
read_first_line() {
    local file="$1"
    [[ -f "$file" ]] || return 1
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        if [[ -z "$line" || "$line" == \#* ]]; then
            continue
        fi
        printf '%s\n' "$line"
        return 0
    done <"$file"
    return 1
}

# ---------------------------------------------------------------------------
# Download / wallpaper helpers
# ---------------------------------------------------------------------------
# Build a deterministic cache filename for a wallpaper URL.
wallpaper_cache_filename() {
    local url="$1"
    local base ext hash

    base="${url%%\?*}"
    base="${base##*/}"
    ext=""
    if [[ "$base" == *.* ]]; then
        ext="${base##*.}"
        ext="${ext,,}"
    fi

    case "$ext" in
        jpg | jpeg | png | webp | avif | bmp) ;;
        *)
            # Unsplash-style URLs use ?fm=jpg instead of a file extension.
            if [[ "$url" =~ [?\&]fm=(jpg|jpeg|png|webp) ]]; then
                ext="${BASH_REMATCH[1]}"
            else
                ext="img"
            fi
            ;;
    esac

    if have_cmd sha256sum; then
        hash="$(printf '%s' "$url" | sha256sum | cut -c1-16)"
    else
        hash="$(printf '%s' "$url" | cksum | tr ' ' '-')"
    fi
    printf '%s.%s\n' "$hash" "$ext"
}

# download_file <url> <destination> [force]
download_file() {
    local url="$1"
    local dest="$2"
    local force="${3:-0}"

    ensure_dir "$(dirname -- "$dest")"

    if [[ -s "$dest" && "$force" != "1" ]]; then
        log_info "using cached download: $dest"
        return 0
    fi

    local tmp="${dest}.part.$$"
    rm -f -- "$tmp"

    if have_cmd curl; then
        log_info "downloading $url"
        if ! curl -fL --retry 3 --retry-delay 1 --connect-timeout 20 -sS --progress-bar -o "$tmp" "$url"; then
            rm -f -- "$tmp"
            die "download failed: $url (check your network connection or use a local file with 'xfrost-wall apply <path>')"
        fi
    elif have_cmd wget; then
        log_info "downloading $url"
        if ! wget -q --show-progress -O "$tmp" "$url"; then
            rm -f -- "$tmp"
            die "download failed: $url (check your network connection or use a local file with 'xfrost-wall apply <path>')"
        fi
    else
        die "neither curl nor wget is installed; install one (sudo pacman -S curl) or use a local wallpaper path"
    fi

    if [[ ! -s "$tmp" ]]; then
        rm -f -- "$tmp"
        die "downloaded file is empty: $url"
    fi

    mv -f -- "$tmp" "$dest"
    log_success "cached wallpaper at $dest"
}

# Set a wallpaper on every XFCE backdrop property (all monitors, all
# workspaces), falling back to feh when XFCE properties are unavailable.
set_xfce_wallpaper() {
    local path="$1"
    [[ -f "$path" ]] || die "wallpaper file not found: $path"

    if [[ "${XFROST_SKIP_LIVE:-0}" == "1" ]]; then
        log_info "live apply disabled (XFROST_SKIP_LIVE=1); wallpaper $path is ready"
        return 0
    fi

    if have_cmd xfconf-query && xfconf-query -c xfce4-desktop -l >/dev/null 2>&1; then
        local prop style applied=0
        # Properties look like:
        #   /backdrop/screen0/monitorDP-1/workspace0/last-image
        # Iterating the live list is what makes multi-monitor and multi-
        # workspace setups work without hardcoding monitor names.
        while IFS= read -r prop; do
            [[ "$prop" == /backdrop/* ]] || continue
            # Modern xfdesktop uses last-image; older versions used image-path.
            [[ "$prop" == */last-image || "$prop" == */image-path ]] || continue

            if xfconf-query -c xfce4-desktop -p "$prop" -s "$path" >/dev/null 2>&1; then
                applied=$((applied + 1))
                # image-style 5 == zoomed. --create keeps new monitors working.
                style="${prop%/*}/image-style"
                xfconf-query -c xfce4-desktop -p "$style" --create -t int -s 5 >/dev/null 2>&1 || true
            fi
        done < <(xfconf-query -c xfce4-desktop -l 2>/dev/null)

        if ((applied > 0)); then
            log_success "wallpaper applied to $applied XFCE backdrop propert$([[ $applied -eq 1 ]] && echo y || echo ies)"
            return 0
        fi
        log_warn "XFCE desktop exposed no usable /backdrop/*/last-image properties"
    fi

    if have_cmd feh; then
        feh --bg-fill "$path"
        log_success "wallpaper applied with feh"
        return 0
    fi

    die "could not apply wallpaper: XFCE backdrop properties were unavailable and feh is not installed (sudo pacman -S feh)"
}

# Convert a CSS-style #RRGGBBAA color to polybar's #AARRGGBB format.
polybar_color() {
    local color="$1"
    if [[ "$color" =~ ^#([0-9A-Fa-f]{6})([0-9A-Fa-f]{2})$ ]]; then
        printf '#%s%s\n' "${BASH_REMATCH[2]}" "${BASH_REMATCH[1]}"
    else
        printf '%s\n' "$color"
    fi
}
