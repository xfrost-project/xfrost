#!/usr/bin/env bash
#
# xfrost installer.
#
# Safe, idempotent, one-command install of the xfrost rice on Arch Linux with
# XFCE on X11. Existing configs are backed up before being replaced.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)"

# Make the shared library resolve this checkout while the installer runs.
# Deliberately NOT exported: installed child scripts should resolve the
# installed tree at ~/.config/xfrost.
XFROST_ROOT="$SCRIPT_DIR"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/scripts/lib.sh"

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
INSTALL_DIR="${CONFIG_HOME}/xfrost"
USER_BIN="${HOME}/.local/bin"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/xfrost"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="${STATE_DIR}/backups/${STAMP}"
export XFROST_BACKUP_DIR="$BACKUP_DIR"

DRY_RUN=0
NO_PACKAGES=0
NO_KEYBINDS=0
NO_AUTOSTART=0
THEME="nord-frost"
LIVE=1

PACKAGES=(
    picom
    polybar
    rofi
    xfce4-settings
    xfconf
    xorg-xprop
    xorg-xrandr
    feh
    curl
    ca-certificates
)

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Installs xfrost for the current user. Safe to run repeatedly; existing
configs are backed up with a timestamp first.

Options:
  --help             Show this help and exit
  --dry-run          Print what would be done; change nothing
  --no-packages      Do not install pacman packages
  --no-keybinds      Do not install XFCE keyboard shortcuts
  --no-autostart     Do not install the picom autostart entry
  --theme <name>     Default theme to apply (default: nord-frost)

Install locations:
  configs:  ~/.config/xfrost
  binaries: ~/.local/bin/xfrost-*
  state:    ~/.local/state/xfrost
  cache:    ~/.cache/xfrost
  backups:  ~/.local/state/xfrost/backups/<timestamp>
EOF
}

run() {
    if ((DRY_RUN == 1)); then
        printf 'DRY-RUN:'
        printf ' %q' "$@"
        printf '\n'
        return 0
    fi
    "$@"
}

do_dir() {
    if ((DRY_RUN == 1)); then
        printf 'DRY-RUN: mkdir -p %q\n' "$1"
        return 0
    fi
    ensure_dir "$1"
}

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
while (($# > 0)); do
    case "$1" in
        -h | --help) usage; exit 0 ;;
        --dry-run) DRY_RUN=1 ;;
        --no-packages) NO_PACKAGES=1 ;;
        --no-keybinds) NO_KEYBINDS=1 ;;
        --no-autostart) NO_AUTOSTART=1 ;;
        --theme)
            [[ $# -ge 2 ]] || die "--theme needs a name (for example: --theme catppuccin-mocha)"
            THEME="$2"
            shift
            ;;
        --theme=*) THEME="${1#*=}" ;;
        *) die "unknown argument: $1 (see --help)" ;;
    esac
    shift
done

if [[ ! "${THEME}" =~ ^[A-Za-z0-9._-]+$ ]]; then
    die "invalid theme name: '$THEME'"
fi
if [[ ! -f "${SCRIPT_DIR}/themes/${THEME}/theme.env" ]]; then
    printf 'Available themes:\n' >&2
    for d in "${SCRIPT_DIR}"/themes/*/; do
        if [[ -f "$d/theme.env" ]]; then
            printf '  %s\n' "$(basename -- "$d")" >&2
        fi
    done
    die "theme not found: $THEME"
fi

# ---------------------------------------------------------------------------
# Pre-flight checks
# ---------------------------------------------------------------------------
log_info "xfrost installer starting (dry run: $([[ $DRY_RUN == 1 ]] && echo yes || echo no))"

if [[ -f /etc/arch-release ]] || grep -q '^ID=arch' /etc/os-release 2>/dev/null; then
    log_success "Arch Linux detected"
else
    if ((DRY_RUN == 1)); then
        log_warn "this system does not look like Arch Linux; continuing because --dry-run was given"
    else
        die "xfrost targets Arch Linux (no /etc/arch-release and ID is not 'arch'). Use --dry-run to preview on other systems."
    fi
fi

if is_x11; then
    log_success "X11 session detected (DISPLAY=${DISPLAY:-unset})"
else
    log_warn "no X11 session detected (DISPLAY='${DISPLAY:-}', XDG_SESSION_TYPE='${XDG_SESSION_TYPE:-}')"
    log_warn "files will be installed, but picom/keybinds/bar cannot be started live; log into XFCE/X11 afterwards"
    LIVE=0
fi

# Guard our most destructive operation: only ever replace subdirectories of
# the project's own install directory.
case "$INSTALL_DIR" in
    */xfrost) ;;
    *) die "refusing to install into unexpected path: $INSTALL_DIR" ;;
esac

# ---------------------------------------------------------------------------
# Packages
# ---------------------------------------------------------------------------
install_packages() {
    if ((NO_PACKAGES == 1)); then
        log_info "skipping package installation (--no-packages)"
        return 0
    fi

    if ((DRY_RUN == 1)); then
        printf 'DRY-RUN: sudo pacman -S --needed --noconfirm'
        printf ' %q' "${PACKAGES[@]}"
        printf '\n'
        return 0
    fi

    have_cmd pacman || die "pacman not found; install dependencies manually or rerun with --no-packages"

    local sudo_cmd=()
    if ((EUID != 0)); then
        have_cmd sudo || die "sudo not found; rerun as root or with --no-packages and install: ${PACKAGES[*]}"
        sudo_cmd=(sudo)
    fi

    log_info "installing packages: ${PACKAGES[*]}"
    if ! "${sudo_cmd[@]}" pacman -S --needed --noconfirm "${PACKAGES[@]}"; then
        die "package installation failed; rerun with --no-packages after installing: ${PACKAGES[*]}"
    fi
    log_success "packages installed"
}

# ---------------------------------------------------------------------------
# Files, symlinks, autostart, rofi
# ---------------------------------------------------------------------------
backup_existing_install() {
    if [[ -d "$INSTALL_DIR" || -L "$INSTALL_DIR" ]]; then
        if ((DRY_RUN == 1)); then
            printf 'DRY-RUN: backup %q -> %q\n' "$INSTALL_DIR" "$BACKUP_DIR"
        else
            local backup
            backup="$(backup_path "$INSTALL_DIR")"
            log_success "backed up existing install to $backup"
        fi
    fi
}

copy_tree() {
    local dir
    do_dir "$INSTALL_DIR"
    for dir in config themes assets scripts bin; do
        if [[ -e "$INSTALL_DIR/$dir" ]]; then
            # Only project-owned subdirectories are removed, after the whole
            # install directory was backed up above.
            run rm -rf -- "${INSTALL_DIR:?}/${dir}"
        fi
        run cp -a "${SCRIPT_DIR}/${dir}" "${INSTALL_DIR}/${dir}"
    done
    if ((DRY_RUN == 0)); then
        find "$INSTALL_DIR" -type f \( -name '*.sh' -o -path '*/bin/xfrost-*' \) -exec chmod +x {} +
    fi
}

link_bins() {
    local src name target resolved_src
    do_dir "$USER_BIN"
    for src in "${INSTALL_DIR}"/bin/xfrost-*; do
        [[ -e "$src" ]] || continue
        name="$(basename -- "$src")"
        target="${USER_BIN}/${name}"
        resolved_src="$(readlink -f -- "$src")"

        if [[ -L "$target" && "$(readlink -f -- "$target")" == "$resolved_src" ]]; then
            log_info "symlink already up to date: $target"
            continue
        fi
        if [[ -e "$target" || -L "$target" ]]; then
            if ((DRY_RUN == 1)); then
                printf 'DRY-RUN: backup and replace %q\n' "$target"
            else
                local backup
                backup="$(backup_path "$target")"
                log_info "backed up $target to $backup"
            fi
        fi
        run rm -f -- "$target"
        run ln -s "$src" "$target"
        log_success "linked $name -> $src"
    done
}

install_autostart() {
    if ((NO_AUTOSTART == 1)); then
        log_info "skipping autostart entry (--no-autostart)"
        return 0
    fi

    local dest="${CONFIG_HOME}/autostart/xfrost-picom.desktop"
    do_dir "$(dirname -- "$dest")"
    if [[ -e "$dest" ]]; then
        if ((DRY_RUN == 1)); then
            printf 'DRY-RUN: backup %q\n' "$dest"
        else
            local backup
            backup="$(backup_path "$dest")"
            log_info "backed up existing autostart entry to $backup"
        fi
    fi
    run cp -a "${INSTALL_DIR}/config/autostart/xfrost-picom.desktop" "$dest"
    log_success "installed autostart entry: $dest"
}

install_rofi_links() {
    local user_rofi="${CONFIG_HOME}/rofi"
    local file target src
    do_dir "$user_rofi"

    for file in config.rasi xfrost.rasi colors.rasi; do
        src="${INSTALL_DIR}/config/rofi/${file}"
        target="${user_rofi}/${file}"

        if [[ -L "$target" && "$(readlink -f -- "$target")" == "$(readlink -f -- "$src")" ]]; then
            continue
        fi
        if [[ -e "$target" || -L "$target" ]]; then
            if ((DRY_RUN == 1)); then
                printf 'DRY-RUN: backup and replace %q\n' "$target"
            else
                local backup
                backup="$(backup_path "$target")"
                log_info "backed up $target to $backup"
            fi
        fi
        run rm -f -- "$target"
        run ln -s "$src" "$target"
    done
    log_success "linked rofi configs into $user_rofi"
}

# ---------------------------------------------------------------------------
# Live setup
# ---------------------------------------------------------------------------
apply_theme() {
    local theme_bin="${INSTALL_DIR}/bin/xfrost-theme"
    if ((DRY_RUN == 1)); then
        printf 'DRY-RUN: %q apply %q\n' "$theme_bin" "$THEME"
        return 0
    fi

    log_info "applying theme: $THEME"
    local skip=0
    ((LIVE == 1)) || skip=1
    if ! XFROST_SKIP_LIVE="$skip" "$theme_bin" apply "$THEME"; then
        log_warn "theme apply reported problems (often a wallpaper download); the rest of the install continues"
    fi
}

setup_keybinds() {
    if ((NO_KEYBINDS == 1)); then
        log_info "skipping keybinds (--no-keybinds)"
        return 0
    fi
    if ((DRY_RUN == 1)); then
        printf 'DRY-RUN: %q\n' "${INSTALL_DIR}/scripts/setup-keybinds.sh"
        return 0
    fi
    if ((LIVE == 0)); then
        log_warn "not an X11 session; keybinds were not installed (rerun inside XFCE/X11 without --no-keybinds)"
        return 0
    fi
    if ! "${INSTALL_DIR}/scripts/setup-keybinds.sh"; then
        log_warn "keybind installation failed; run ${INSTALL_DIR}/scripts/setup-keybinds.sh manually"
    fi
}

setup_compositor_and_bar() {
    if ((DRY_RUN == 1)); then
        printf 'DRY-RUN: %q -c xfwm4 -p /general/use_compositing --create -t bool -s false\n' xfconf-query
        printf 'DRY-RUN: %q start --daemon\n' "${INSTALL_DIR}/bin/xfrost-picom"
        printf 'DRY-RUN: %q start\n' "${INSTALL_DIR}/bin/xfrost-bar"
        return 0
    fi

    if ((LIVE == 0)); then
        log_warn "not an X11 session; skipping picom and bar startup"
        return 0
    fi

    # Explicit ordering: xfwm4 compositing off BEFORE picom starts.
    if have_cmd xfconf-query; then
        if xfwm_compositing_set false; then
            log_success "xfwm4 compositing disabled"
        fi
    else
        log_warn "xfconf-query not found; xfrost-picom will try to disable xfwm4 compositing itself"
    fi

    if ! "${INSTALL_DIR}/bin/xfrost-picom" start --daemon; then
        log_warn "picom did not start; xfwm4 compositing should have been restored automatically"
    fi
    if ! "${INSTALL_DIR}/bin/xfrost-bar" start; then
        log_warn "bar did not start; run 'xfrost-bar status' for details"
    fi
}

# ---------------------------------------------------------------------------
# Main flow
# ---------------------------------------------------------------------------
install_packages
backup_existing_install
copy_tree
link_bins
install_autostart
install_rofi_links
do_dir "$STATE_DIR"
do_dir "${XDG_CACHE_HOME:-$HOME/.cache}/xfrost/wallpapers"
apply_theme
setup_keybinds
setup_compositor_and_bar

# Final summary (non-fatal).
if ((DRY_RUN == 1)); then
    printf 'DRY-RUN: %q\n' "${INSTALL_DIR}/bin/xfrost-doctor"
else
    log_info "running diagnostics"
    if ! "${INSTALL_DIR}/bin/xfrost-doctor"; then
        log_warn "doctor reported failures; see the fixes above"
    fi
fi

printf '\n'
log_success "xfrost installation complete"
printf '  theme:        %s\n' "$THEME"
printf '  configs:      %s\n' "$INSTALL_DIR"
printf '  binaries:     %s/xfrost-*\n' "$USER_BIN"
printf '  state:        %s\n' "$STATE_DIR"
printf '  backups:      %s\n' "$BACKUP_DIR"
printf '  picom log:    %s/logs/picom-wrapper.log\n' "$STATE_DIR"
printf '\n'
printf 'Next steps:\n'
printf '  xfrost-theme list          # list themes\n'
printf '  xfrost-theme next          # Super+T\n'
printf '  xfrost-wall next           # Super+W\n'
printf '  xfrost-bar toggle          # Super+B\n'
printf '  xfrost-picom status        # compositor state\n'
printf '  xfrost-doctor              # full diagnostics\n'
printf '\n'
printf 'Rollback: configs were backed up under %s. To undo compositor\n' "$BACKUP_DIR"
printf 'changes run: xfconf-query -c xfwm4 -p /general/use_compositing --create -t bool -s true\n'
