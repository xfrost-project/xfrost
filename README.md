# xfrost

**A frosted-glass XFCE rice for Arch Linux, inspired by Omarchy.**

xfrost turns a stock XFCE desktop on X11 into a calm, cohesive, keyboard-driven
desktop: translucent polybar, blurred windows, rounded corners, soft shadows,
and three coordinated dark/cool themes with live switching.

```text
┌──────────────────────────────────────────────────────────────┐
│ 1  term           nord-frost         cpu 12%  mem 38%  09:41 │
│                                                              │
│   ╭────────────────────────────────────────────────────╮     │
│   │  ~ ❯ xfrost-theme next                             │     │
│   │  theme applied: catppuccin-mocha                   │     │
│   │  ~ ❯ xfrost-wall random                            │     │
│   │  wallpaper applied to 2 backdrop properties        │     │
│   ╰────────────────────────────────────────────────────╯     │
│                                                              │
└──────────────────────────────────────────────────────────────┘
```

## Features

- **Frosted glass everywhere** — picom blur (`dual_kawase`), subtle transparency,
  12 px rounded corners and soft shadows.
- **Live theme switching** — GTK, icons, cursor, fonts, polybar and rofi update
  without logging out.
- **Live wallpaper switching** — next/prev/random or any URL/local file, applied
  to every XFCE monitor and workspace.
- **Two bars, one command** — polybar is primary, xfce4-panel is the automatic
  fallback. Toggle safely at any time.
- **Compositor watchdog** — xfrost disables xfwm4 compositing before starting
  picom and restores it automatically if picom crashes. No black screens.
- **Keyboard-first** — Super-based shortcuts for themes, wallpapers, rofi,
  terminal, bar and compositor.
- **Safe installer** — idempotent, timestamped backups, dry-run mode, no
  binaries in the repo.
- **Static showcase site** in `site/` — vanilla HTML/CSS/JS, works via `file://`.

## Important: compositor safety

> **picom and xfwm4's built-in compositor conflict.** Running both is a common
> cause of black screens and broken window decorations.

xfrost therefore:

1. disables xfwm4 compositing **before** starting picom, and
2. runs picom under `bin/xfrost-picom`, a watchdog that re-enables xfwm4
   compositing automatically if picom fails to start or exits unexpectedly.

If picom dies, you keep a working (non-blurred) desktop instead of a black one.
The failure is logged to `~/.local/state/xfrost/logs/picom-wrapper.log`.

## Requirements

- **Arch Linux** (or an Arch-based distro)
- **XFCE** desktop environment
- an **X11 session** (Wayland is not supported)
- `sudo` for the optional package installation step

## Quick install

```bash
git clone https://github.com/xfrost-project/xfrost.git xfrost
cd xfrost
./install.sh
```

The installer is safe to run again. It:

- installs the Arch packages listed below (skip with `--no-packages`),
- backs up any existing `~/.config/xfrost` to a timestamped directory,
- copies configs to `~/.config/xfrost`,
- symlinks the CLIs into `~/.local/bin`,
- installs the picom autostart entry and Super-key shortcuts,
- disables xfwm4 compositing and starts the picom watchdog and polybar,
- applies the default theme (`nord-frost`) and runs diagnostics.

Useful flags:

```bash
./install.sh --help
./install.sh --dry-run          # show every action, change nothing
./install.sh --no-packages      # manage dependencies yourself
./install.sh --no-keybinds      # keep your existing shortcuts
./install.sh --no-autostart     # do not add the picom autostart entry
./install.sh --theme catppuccin-mocha
```

## Manual installation

Install the dependencies yourself:

```bash
sudo pacman -S --needed picom polybar rofi xfce4-settings xfconf \
  xorg-xprop xorg-xrandr feh curl ca-certificates
```

Then run the installer without touching packages:

```bash
./install.sh --no-packages
```

Optional extras (not required, never installed automatically):

- **Nerd Font / JetBrains Mono** — for the intended polybar glyphs. The bar
  falls back to your default font if they are missing.
- **Papirus icon theme** — the themes reference `Papirus-Dark`. Without it,
  xfrost warns and keeps your current icons. Available in the official Arch
  repositories (`papirus-icon-theme`), or change `ICON_THEME` in
  `themes/*/theme.env`.
- **A compositor-aware wallpaper tool** — not needed; xfrost uses XFCE
  `xfconf` first and `feh` as fallback.

## Usage

All tools use the `xfrost-` prefix and support `--help`.

### Themes

```bash
xfrost-theme list              # installed themes, current one marked with *
xfrost-theme current           # print the active theme
xfrost-theme apply tokyo-night # apply a theme by name
xfrost-theme next              # next alphabetically (wraps)
xfrost-theme prev              # previous alphabetically (wraps)
```

A theme apply updates:

- GTK theme, icon theme, cursor theme and fonts (live via `xfconf`),
- `~/.config/gtk-3.0/settings.ini` (managed block, backed up),
- the wallpaper,
- polybar colors (and restarts polybar if it is active),
- the rofi palette.

The current theme is stored in `~/.local/state/xfrost/current-theme`.

### Wallpapers

```bash
xfrost-wall list                  # numbered list from assets/wallpapers.txt
xfrost-wall next                  # next wallpaper (wraps)
xfrost-wall prev                  # previous wallpaper
xfrost-wall random                # random wallpaper
xfrost-wall apply <url-or-path>   # apply a specific image
xfrost-wall apply --force <url>   # re-download a cached URL
xfrost-wall current               # print the current file path
```

URLs are downloaded once to
`${XDG_CACHE_HOME:-$HOME/.cache}/xfrost/wallpapers/` using a deterministic
filename (hash of the URL). Blank lines and `#` comments in the list are
ignored.

Applying a wallpaper iterates every live `xfce4-desktop` property matching
`/backdrop/*/last-image`, so all monitors and workspaces are covered. If XFCE
backdrop properties are unavailable, xfrost falls back to `feh --bg-fill`.

### Bar

```bash
xfrost-bar start      # start polybar (xfce4-panel fallback if unavailable)
xfrost-bar stop       # stop the active bar(s)
xfrost-bar restart    # restart the active bar
xfrost-bar toggle     # polybar <-> xfce4-panel
xfrost-bar status     # show which bar is running
xfrost-bar fallback   # stop polybar, restore xfce4-panel
```

`start` only hides xfce4-panel after polybar has started successfully. The
active mode is stored in `~/.local/state/xfrost/bar-mode`.

### Picom watchdog

```bash
xfrost-picom start                  # foreground watchdog (debugging)
xfrost-picom start --daemon         # background watchdog (autostart)
xfrost-picom stop                   # stop and restore xfwm4 compositing
xfrost-picom stop --keep-xfwm-off   # stop but leave xfwm4 compositing off
xfrost-picom restart                # daemonized restart
xfrost-picom status                 # wrapper/picom/compositing state
xfrost-picom enable-xfwm-compositing
xfrost-picom disable-xfwm-compositing
```

The watchdog:

- verifies an X11 session and a picom config exist,
- disables `xfwm4 /general/use_compositing` before launching picom,
- records its own PID and picom's PID under `${XDG_RUNTIME_DIR:-/tmp}`,
- traps termination and restores xfwm4 compositing when killed externally,
- restores xfwm4 compositing if picom exits unexpectedly or fails to start,
- logs everything to `~/.local/state/xfrost/logs/picom-wrapper.log`.

### Doctor

```bash
xfrost-doctor            # PASS/WARN/FAIL report; exits 1 on failures
xfrost-doctor --no-fail  # always exit 0
```

Checks OS, X11/XFCE session, required commands, compositor state, picom
config, bar, rofi config, wallpaper state, keybinds and autostart. Every warning
and failure includes a fix command.

## Keybindings

| Shortcut | Action |
| --- | --- |
| `Super` + `t` | `xfrost-theme next` |
| `Super` + `w` | `xfrost-wall next` |
| `Super` + `Shift` + `w` | `xfrost-wall random` |
| `Super` + `d` | `rofi -show drun` |
| `Super` + `Return` | `exo-open --launch TerminalEmulator` |
| `Super` + `b` | `xfrost-bar toggle` |
| `Super` + `Shift` + `r` | `xfrost-picom restart` |

Shortcuts are installed with `xfconf-query` into the `xfce4-keyboard-shortcuts`
channel (`/commands/custom/...`). The previous shortcut dump is backed up first.
Re-run without wiping anything:

```bash
~/.config/xfrost/scripts/setup-keybinds.sh
```

If a shortcut does not fire, check **Settings → Keyboard → Application
Shortcuts** for an XFWM4 conflict on the same key; the script warns about these.
`rofi` must be installed for `Super+D`.

## Customization

### Add a theme

```bash
mkdir -p ~/.config/xfrost/themes/my-theme
cp ~/.config/xfrost/themes/nord-frost/wallpaper.txt ~/.config/xfrost/themes/my-theme/
$EDITOR ~/.config/xfrost/themes/my-theme/theme.env
xfrost-theme apply my-theme
```

`theme.env` is plain `KEY=VALUE` (no shell commands, no `$`, no backticks —
xfrost parses only whitelisted keys). Required keys:

| Key | Meaning |
| --- | --- |
| `THEME_NAME` | Display name |
| `GTK_THEME` | GTK theme (e.g. `Adwaita-dark`) |
| `ICON_THEME` | Icon theme (e.g. `Papirus-Dark`) |
| `CURSOR_THEME` | Cursor theme |
| `FONT_NAME` | UI font, e.g. `Sans 10` |
| `MONOSPACE_FONT` | Monospace font, e.g. `Monospace 10` |
| `BAR_BG` | Bar background, CSS order `#RRGGBBAA` |
| `BAR_FG` | Bar foreground `#RRGGBB` |
| `BAR_ACCENT` / `BAR_ACCENT2` | Accents |
| `BAR_MUTED` / `BAR_URGENT` | Muted / alert colors |
| `ROFI_BG` | Rofi background `#RRGGBBAA` |
| `ROFI_FG` / `ROFI_ACCENT` / `ROFI_MUTED` | Rofi palette |

Polybar uses `#AARRGGBB` internally; `apply-polybar.sh` converts from the CSS
order so theme files stay intuitive. Fonts and GTK/icon themes are optional —
missing ones produce warnings, not failures.

`wallpaper.txt` contains one URL or local image path (comments allowed). Theme
wallpapers are downloaded and cached like any other wallpaper.

### Change colors without a new theme

Edit `~/.config/xfrost/config/polybar/colors.ini` (polybar) and
`~/.config/xfrost/config/rofi/colors.rasi` (rofi), then
`xfrost-bar restart`. Re-applying a theme regenerates both files.

### Wallpaper list

Edit `~/.config/xfrost/assets/wallpapers.txt`, one URL or path per line. Then
`xfrost-wall next`. The list is copied from the repo on each install run.

## How it works

```text
~/.config/xfrost/              <- project-managed tree
├── config/{picom,polybar,rofi,gtk-3.0,autostart}/
├── themes/<name>/{theme.env,wallpaper.txt}
├── assets/wallpapers.txt
├── scripts/                   <- shared lib + apply scripts
└── bin/                       <- CLI implementations

~/.local/bin/xfrost-*          <- symlinks into ~/.config/xfrost/bin
~/.config/rofi/{config,xfrost,colors}.rasi
                              <- symlinks into ~/.config/xfrost/config/rofi
~/.config/autostart/xfrost-picom.desktop
~/.local/state/xfrost/         <- current theme/wallpaper, bar mode, logs, backups
~/.cache/xfrost/wallpapers/    <- downloaded wallpapers
```

Changing XFCE's xfwm4 compositing, GTK settings and shortcuts is done live with
`xfconf-query`; no logout is required. The only files outside
`~/.config/xfrost` that xfrost edits for theming are the GTK settings files
(`~/.config/gtk-3.0/settings.ini` and, only when it already exists,
`~/.gtkrc-2.0`). Both get a marked managed block and a backup first.

## Troubleshooting

### Black screen or broken decorations after starting picom

This is the xfwm4/picom compositor conflict. Recover immediately:

```bash
xfrost-picom stop
xfconf-query -c xfwm4 -p /general/use_compositing --create -t bool -s true
```

If the window manager itself is gone:

```bash
xfwm4 --replace &
```

Then inspect `~/.local/state/xfrost/logs/picom-wrapper.log`. If picom keeps
crashing, try a different backend in `~/.config/xfrost/config/picom/picom.conf`:

```ini
backend = "glx";      # default
# backend = "xrender";  # no/fewer effects, broad compatibility
# backend = "egl";
```

### picom will not start

```bash
xfrost-picom status
tail -n 50 ~/.local/state/xfrost/logs/picom-wrapper.log
picom --config ~/.config/xfrost/config/picom/picom.conf --diagnostics
```

The watchdog restores xfwm4 compositing automatically, so you should still have
a working desktop. Common causes: another compositor already running, a GPU
driver issue (switch backend), or a corrupt config.

### polybar is missing fonts or modules

- Install a monospace/Nerd font or edit `font-0`/`font-1`/`font-2` in
  `~/.config/xfrost/config/polybar/config.ini`.
- Check the log: `~/.local/state/xfrost/logs/polybar.log`.
- If the system tray looks odd on multi-monitor, only one bar owns the tray;
  remove `tray-position` from extra bars or use a single monitor.
- The network module auto-detects an interface. If it picks the wrong one, set
  `interface = wlan0` (or your NIC) in `[module/network]`.
- Remove `pulseaudio` from `modules-right` if you do not use PulseAudio.
- `xfrost-bar fallback` restores xfce4-panel at any time.

### rofi does not use the xfrost theme

```bash
ls -l ~/.config/rofi/{config,xfrost,colors}.rasi
rofi -show drun -config ~/.config/xfrost/config/rofi/config.rasi
```

The installer symlinks the three rofi files into `~/.config/rofi` (backing up
existing files). If you removed the symlinks, rerun `./install.sh --no-packages`
or recreate them manually:

```bash
ln -sfn ~/.config/xfrost/config/rofi/config.rasi ~/.config/rofi/config.rasi
ln -sfn ~/.config/xfrost/config/rofi/xfrost.rasi ~/.config/rofi/xfrost.rasi
ln -sfn ~/.config/xfrost/config/rofi/colors.rasi ~/.config/rofi/colors.rasi
```

### Wallpaper does not change on multi-monitor setups

xfrost iterates the live XFCE backdrop properties. Verify them and force a
refresh:

```bash
xfconf-query -c xfce4-desktop -l | grep /backdrop/
xfdesktop --reload
xfrost-wall next
```

If your compositor/desktop setup has no XFCE backdrop properties (for example
you replaced xfdesktop), install `feh`; xfrost falls back to
`feh --bg-fill`. You can also set a wallpaper manually:

```bash
xfconf-query -c xfce4-desktop -p /backdrop/screen0/monitor0/workspace0/last-image -s /path/to/image.jpg
```

### After a crash, compositing stays off

```bash
xfrost-picom status
xfrost-picom enable-xfwm-compositing
xfrost-picom start --daemon
```

### Check everything

```bash
xfrost-doctor
```

## Uninstall / rollback

1. Stop the managed processes and restore xfwm4 compositing:

   ```bash
   xfrost-picom stop
   xfrost-bar stop
   ```

2. Remove the symlinks and autostart entry:

   ```bash
   rm -f ~/.local/bin/xfrost-theme ~/.local/bin/xfrost-wall \
         ~/.local/bin/xfrost-bar ~/.local/bin/xfrost-picom \
         ~/.local/bin/xfrost-doctor
   rm -f ~/.config/autostart/xfrost-picom.desktop
   ```

   If `~/.config/rofi/{config,xfrost,colors}.rasi` are still symlinks into
   `~/.config/xfrost`, remove them too (check with `ls -l` first; do not delete
   files you created yourself):

   ```bash
   ls -l ~/.config/rofi/config.rasi ~/.config/rofi/xfrost.rasi ~/.config/rofi/colors.rasi
   rm -f ~/.config/rofi/config.rasi ~/.config/rofi/xfrost.rasi ~/.config/rofi/colors.rasi
   ```

3. Restore any files xfrost replaced. Backups live in
   `~/.local/state/xfrost/backups/<timestamp>/` (xfrost, autostart and rofi
   backups are kept under the timestamp of the install run). Move the desired
   files back, for example:

   ```bash
   ls ~/.local/state/xfrost/backups/
   cp -a ~/.local/state/xfrost/backups/<timestamp>/xfrost/. ~/.config/xfrost/
   ```

   The trailing `/.` copies the backup contents over the current install
   without nesting another `xfrost` directory.

4. Remove xfrost's own directories when you no longer need the backups:

   ```bash
   rm -rf ~/.config/xfrost ~/.local/state/xfrost ~/.cache/xfrost
   ```

   Only do this after confirming the backups are not needed. xfrost never runs
   broad deletes on your home directory.

5. Re-enable the XFCE compositor if you are not using another one:

   ```bash
   xfconf-query -c xfwm4 -p /general/use_compositing --create -t bool -s true
   ```

6. Remove the keybindings in **Settings → Keyboard → Application Shortcuts**
   if desired (they are named after the commands).

## Project layout

```text
xfrost/
├── install.sh
├── bin/                  # xfrost-theme, xfrost-wall, xfrost-bar,
│                         # xfrost-picom, xfrost-doctor
├── config/               # picom, polybar, rofi, gtk template, autostart
├── scripts/              # lib.sh + apply/apply scripts + keybinds
├── themes/               # nord-frost, catppuccin-mocha, tokyo-night
├── assets/wallpapers.txt # URL-only wallpaper catalogue
├── site/                 # static vanilla showcase site
├── README.md
├── LICENSE
└── .gitignore
```

No images, fonts or other binaries are stored in the repository. Wallpapers are
downloaded at runtime and cached under `~/.cache/xfrost`.

## License

MIT — see [LICENSE](LICENSE). Copyright 2026 xfrost contributors.

Wallpaper URLs point to Unsplash images, used under the
[Unsplash License](https://unsplash.com/license).
