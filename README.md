# CachyOS / Niri dotfiles

This is the reproducible, Linux-native source repository for Maikel's
user-level CachyOS configuration. Git versions the repository and
[chezmoi](https://www.chezmoi.io/) applies selected files into the home
directory. The live configuration—such as `~/.config/niri`—is never edited
directly by repository maintenance.

## Scope

The repository currently reproduces only the user-level features that have
been deliberately migrated. It is not yet a complete CachyOS installer and
does not recreate the operating system, drivers, accounts, secrets, or every
installed application.

## Structure

```text
chezmoi/                  chezmoi source tree for home-directory files
  dot_config/niri/        managed ~/.config/niri fragments
  dot_config/dms/ DMS settings merge script
  dot_config/quickshell/bar/ repository-owned Quickshell bar; see docs/shell.md
  dot_config/matugen/     matugen config and templates (Niri colors, Z13 window color, Ghostty, Zen, Vicinae, Hylki); see docs/dms.md
  dot_config/systemd/user/ managed ~/.config/systemd/user units
  dot_config/environment.d/ session environment (SSH agent socket)
  dot_config/git/         allowed signers for SSH commit signatures
  dot_config/fish/        Fish helpers (conf.d, functions)
  dot_config/ghostty/     terminal configuration; see docs/terminal.md
  dot_config/alacritty/   fallback terminal configuration
  dot_config/zed/         editor settings
  dot_config/private_zen/ Zen Browser userChrome.css on DMS colours; see docs/dms.md
  dot_config/nvim/        Neovim (LazyVim) configuration and plugin lockfile; see docs/editor.md
  dot_config/vicinae/     launcher theme and glass, imported into settings.json; see docs/launcher.md
  dot_config/mimeapps.list default applications
  dot_config/xdg-terminals.list terminal for launcher-started terminal apps (Ghostty)
  dot_config/beets/genres/ genre whitelist and canonical tree for music-genre; see docs/music-genres.md
  dot_config/wallpapers/  wallpaper repositories cloned by wallpaper-favorites
  dot_claude/skills/check-lyrics/ Claude Code skill for plain lyrics; see docs/music.md
  dot_gitconfig           Git credential helper
  private_dot_ssh/        SSH client configuration
  dot_local/bin/          deployed helper scripts
  dot_local/share/applications/ desktop-entry overrides (Blip via xwayland-scaled, Noctalia hidden)
dms/look.json              DMS settings for the mat-glass look; see docs/dms.md
dms/plugin_settings.json   pinned DMS plugin settings (currently none); see docs/dms.md
dms/plugins.lock.json      DMS registry plugins pinned to exact commits (currently none); see docs/dms.md
dms/session.json           DMS session-state keys (terminal override); see docs/terminal.md
extensions/vicinae-writing/ Vicinae Writing Tools extension (TypeScript), built by scripts/build-vicinae-extensions.sh; see docs/writing.md
scripts/                  idempotent operational helpers
system/                   explicitly installed system integration files
packages/                 official, AUR, and Flatpak package manifests
docs/adr/                 architecture decision records
docs/maintenance.md       shared change and verification workflow
docs/dms.md               DMS shell: service layer and fallback bar, the look, matugen, idle/lock
docs/shell.md             own Quickshell bar: layout, switching bars, colours, widgets (ADR-0027, ADR-0029)
docs/shell-design.md      design contract for the own bar: islands, states, tokens, motion; interactive prototype in docs/design/
docs/greeter.md           login screen: greetd running the DMS greeter
docs/pictures.md          ~/Pictures layout, wallpaper favourites, screenshots, viewers
docs/terminal.md          Ghostty: configuration, opening windows, colours, fallback
docs/editor.md            Neovim with LazyVim: first start, plugin updates, colours, sudoedit
docs/tablet.md            Z13 tablet use: keyboard detection, auto-rotation, on-screen keyboard, power key
docs/gaming.md            Steam session, greeter session list, Steam-to-Niri switch (ADR-0022, ADR-0023)
docs/launcher.md          Vicinae launcher, clipboard history, and Handy dictation (ADR-0024)
docs/browsers.md          URL router: links to the private or work browser by rule (ADR-0032)
docs/bookmarks.md         Raindrop.io bookmark launcher on Mod+Ctrl+Space, opening through the URL router
docs/proton-drive.md      Proton Drive: official CLI and an rclone mount on ~/ProtonDrive for Nautilus (ADR-0033)
docs/music.md             music CDs: rip-cd with whipper and beets into ~/Music, music-sync to Proton Drive (ADR-0034)
docs/writing.md           Writing Tools: fix, rewrite, and translate with Ollama, Claude on request (ADR-0026)
docs/music-genres.md      genre vocabulary and rules for the CD library; plan for the existing albums
docs/anytype.md           Anytype for the CD collection: anytype-cd and the MCP server on its local API (ADR-0035)
docs/desktop-migration.md phased plan for the Noctalia to DMS / greetd migration (ADR-0013, ADR-0015)
tests/                    repository validation
```

`chezmoi/.chezmoiignore` excludes the tracked `.keep` placeholders and the
Neovim colours that DMS generates. Review the chezmoi diff before every
explicit deployment.

DankMaterialShell (DMS) writes `dms/layout.kdl` and `dms/colors.kdl` from the
active wallpaper palette; the managed `config.kdl` includes both optionally, so
the Niri focus ring width and color follow DMS's theme on every change. These
generated, wallpaper-dependent files are runtime state and are intentionally
not stored in Git.

DMS is the service layer under the own Quickshell bar (see docs/shell.md),
which has been the daily bar since 2026-10-05, and stays available as the
fallback bar. Its mat-glass look comes from `dms/look.json`, applied by
`scripts/dms-apply-look.sh`, with the built-in launcher button, workspace
switcher and running-apps widgets. The five repository bar plugins were
retired when the own bar took over. DMS runs no registry plugins and records
no clipboard history; the launcher is Vicinae (see below).
Zen Browser takes the DMS glass and colours, with each space's colour shown
only in small cues, through a matugen template and a managed
`userChrome.css` linked into the profile by `scripts/dms-link-zen-theme.sh`.
With the Z13 keyboard cover detached, the panel follows the accelerometer and
the squeekboard on-screen keyboard is available; see
[docs/tablet.md](docs/tablet.md) and
[ADR-0020](docs/adr/ADR-0020-use-stock-niri-with-squeekboard-and-detach-gated-rotation.md).
DMS's own built-in lock screen stays; see
[ADR-0015](docs/adr/ADR-0015-use-the-dms-greeter-under-greetd-and-keep-the-dms-lock-screen.md).
All of this, including how to iterate on the look and restart the shell, is
documented in [docs/dms.md](docs/dms.md). The login
screen, greetd running the DMS greeter, is documented in
[docs/greeter.md](docs/greeter.md).

The former Noctalia configuration is preserved only as the `noctalia-final`
Git tag; ADR-0002, ADR-0004, ADR-0005, ADR-0006, ADR-0007, and ADR-0011
describe it and are superseded by
[ADR-0013](docs/adr/ADR-0013-replace-noctalia-with-dms-and-quickshell-surfaces.md).

On a 2025 ROG Flow Z13 (`GZ302*`), the matugen `z13_window` template also
sends the primary color to the rear window light through `z13ctl`. The helper
is a no-op on other hardware and always targets `lightbar`, never the
keyboard; see [docs/dms.md](docs/dms.md#z13-rear-window-color).

## Packages

The baseline is a CachyOS installation with the "Niri / Noctalia" desktop
profile, which installs `cachyos-niri-noctalia` and with it Niri, the cursor
theme, and the desktop portals. That profile stays the baseline for those
pieces even though DMS, not Noctalia, is the deployed shell; Noctalia remains
on disk unused. The `noctalia` package stays installed because the profile
requires it; a managed desktop-entry override
(`chezmoi/dot_local/share/applications/dev.noctalia.Noctalia.desktop`)
hides it from the launcher. `packages/pacman.txt` records only what the managed
configuration, helpers, validation, and documented setup need on top of or
from within that baseline — including `dux-shell`, `quickshell`,
`matugen`, and `cava`. Kernel, bootloader, driver, and other installer-owned
packages are deliberately not recorded; see ADR-0009.

Pending updates from all three sources show in the bar through the DMS
`systemUpdate` widget, whose "Update All" runs the managed `system-update`
helper; see the maintenance guide for what it checks (ADR-0025).
Compare the manifests with the machine at any time:

```fish
./scripts/check-packages.sh
```

It lists packages that are missing and packages that are installed only as a
dependency of something else, which an orphan cleanup could remove. Mark the
latter as explicitly installed with:

```fish
./scripts/check-packages.sh --mark-explicit
```

Install the recorded official packages on a fresh machine with:

```fish
sudo pacman -S --needed (sed 's/#.*//' packages/pacman.txt | string trim | string match --invert '')
```

`packages/aur.txt` lists the unavoidable AUR packages with their rationale.
Install them individually with `paru`; bootstrap installs `z13ctl-bin` itself
on a detected GZ302 Flow Z13 and nothing on other hardware. The login screen
(`greetd`, `acl`, and the AUR `greetd-dms-greeter-bin`) is not installed by
bootstrap either; it is a separate, explicitly approved step run with
`./scripts/setup-greetd.sh`, see [docs/greeter.md](docs/greeter.md).

`packages/flatpak.txt` is the last-resort tier for software without an official
or AUR package; each entry names the guide that documents its installation.

## Gaming

Install the recorded CachyOS gaming stack with:

```fish
sudo pacman -S --needed cachyos-gaming-meta cachyos-gaming-applications
```

This is equivalent to selecting `Install Gaming packages` in CachyOS Hello. It
installs the gaming libraries and applications maintained by CachyOS, including
Steam. Steam downloads, account state, compatibility data, and shader caches
remain machine-local and are not managed by this repository.

On a detected 2025 Z13, `scripts/bootstrap.sh` automatically installs
`z13ctl-bin` with `paru` or `yay`, installs the narrowly scoped lightbar udev
rule, applies the dotfiles, and applies the DMS look. No logout or separate
activation step is required. Other hardware skips the entire Z13 setup.

A second login session, "Steam" (Big Picture through gamescope), is
selectable at the greeter after "Niri"; its "Switch to Desktop" continues
into Niri without a new login. The session list is a separate, explicitly
approved step run with `./scripts/setup-sessions.sh`, not part of bootstrap;
see [docs/gaming.md](docs/gaming.md),
[ADR-0022](docs/adr/ADR-0022-add-a-steam-big-picture-session-with-gamescope-session-cachyos.md),
and [ADR-0023](docs/adr/ADR-0023-own-the-greeter-session-list-and-hand-steam-over-to-niri.md).

## DMS startup

DMS is started by its own packaged systemd user unit, `dms.service`, which is
bound to `niri.service` and enabled through a chezmoi-managed symlink in
`niri.service.wants/`. Niri's autostart fragment does not spawn DMS as well.
Restart the shell with:

```fish
dms-reset
```

## Wallpaper favourites

The DMS wallpaper picker reads one flat folder, so `~/Pictures/Wallpapers`
holds only symlinks. `wallpaper-favorites` creates them from the images
starred in Files (Nautilus) under `~/Pictures/Libraries`, and the
chezmoi-enabled `wallpaper-favorites.path` user unit runs it whenever a star
changes. After the first deployment the unit needs one manual start:

```fish
systemctl --user daemon-reload
systemctl --user start wallpaper-favorites.path
wallpaper-favorites pull
```

See [docs/pictures.md](docs/pictures.md) and
[ADR-0016](docs/adr/ADR-0016-mirror-nautilus-stars-into-the-dms-wallpaper-folder.md).

## Shell, terminal, editor and defaults

The repository pins DMS's look and plugin settings (see
[docs/dms.md](docs/dms.md)), Fish helpers under `conf.d/` and `functions/`,
the Ghostty and fallback Alacritty configurations, Zed settings, the Neovim
(LazyVim) configuration, the default-application handlers in `mimeapps.list`,
and a `.gitconfig` that uses the GitHub CLI as credential helper and signs
commits and tags with the SSH key from Proton Pass. Git identity is not managed; set it per repository or
locally.

Ghostty is the terminal on `Mod3+Return`; Alacritty stays installed as an
unbound fallback. See [docs/terminal.md](docs/terminal.md) and
[ADR-0017](docs/adr/ADR-0017-use-ghostty-as-the-terminal.md).

Vicinae is the launcher on `Mod+Space` and the clipboard history on `Mod+V`;
Handy is offline dictation on `Mod+D`. They replace DMS Spotlight and its
registry plugins. See [docs/launcher.md](docs/launcher.md) and
[ADR-0024](docs/adr/ADR-0024-replace-dms-spotlight-with-vicinae-and-add-handy-dictation.md).

`Mod+I` opens Writing Tools, a repository-built Vicinae extension that fixes,
rewrites, or translates the selected text (Dutch and English) with a local
Ollama model and pastes the result over the selection; Claude is one
shortcut away for a second opinion. See [docs/writing.md](docs/writing.md)
and [ADR-0026](docs/adr/ADR-0026-local-first-writing-tools-with-ollama-and-claude-on-request.md).

Zed is the main editor. Neovim with LazyVim is the terminal editor and what
`EDITOR`, `VISUAL`, and thus `sudoedit` open; its first start downloads the
plugins pinned in `lazy-lock.json`. Plain `vim` comes from `gvim`. See
[docs/editor.md](docs/editor.md) and
[ADR-0018](docs/adr/ADR-0018-use-neovim-with-lazyvim-as-the-terminal-editor.md).

Files that CachyOS installs from `/etc/skel` and that are unchanged, such as
`.zshrc` and the Micro settings, are deliberately not managed. `config.fish` is
managed only to replace CachyOS's fastfetch greeting with an empty one.
Zed and the XDG MIME database rewrite their own files; review the resulting
`chezmoi status` drift and promote or revert it. See ADR-0008.

Restart the shell with the managed Fish function:

```fish
dms-reset
```

Niri has four named workspaces: `inbox` (mail, Blip, Anytype), `browse` (Zen,
Firefox), `code` (terminals, Zed, Meld, Claude) and `game` (Steam, Heroic,
Lutris, Goverlay and their games); the file manager and viewers open on the
current workspace.

The Niri hotkey overlay (Mod+Shift+/) is curated by hand: every bind in
`cfg/keybinds.kdl` carries either `hotkey-overlay-title="..."` or
`hotkey-overlay-title=null`, so a new bind must choose one. The list is kept
at 39 titled binds (target about 40), keyboard-only: window, workspace, layout, bar, launcher,
dictation and screenshot binds, without the application launchers and media
keys.
`hide-not-bound` in `cfg/misc.kdl` drops Niri's hardcoded actions that have
no bind. Niri re-renders the overlay on a config reload only when the binds
or the Mod key change; a change to the `hotkey-overlay` section alone shows
up after the next bind change or restart.

## XWayland applications and HiDPI

Blip runs through XWayland and renders unscaled because xwayland-satellite
maps X11 pixels onto physical pixels; the managed desktop entry starts it
through `xwayland-scaled`, which reads the focused output's scale from niri,
rounds it, and writes the matching `Xft.dpi` (96 per scale step) into the X
resource database with `xprop` before starting the app. Skiko, Compose's
rendering layer, reads `Xft.dpi` and applies it, whereas JVM options are
stripped by Blip's Conveyor launcher and `J2D_UISCALE` is overridden by Skiko.
Fractional factors are truncated by the JDK, so on the 1.75 display Blip
renders at 2x, slightly larger than native apps. The resource is set per
launch because Xwayland starts on demand and the scale may differ per
display, so restart Blip after moving it. Any X11 app that reads `Xft.dpi`
benefits as well. The entry uses the `~` form because Quickshell, which DMS
uses to read desktop entries, rejects `\$` escapes in Exec.

## Secrets

GNOME Keyring provides the Secret Service, Proton Pass holds private secrets
and runs the SSH agent that also signs commits, and 1Password holds work
secrets. Setup and the one-time login are in [docs/secrets.md](docs/secrets.md);
see ADR-0012 and ADR-0031.

## Browsers

Links from other applications go through `url-router`, the default handler
for `http` and `https`, which opens each one in the private or work browser
by rule. Roles, rules and switching browsers are in
[docs/browsers.md](docs/browsers.md); see ADR-0032.

## Proton Drive

The official `proton-drive` CLI handles transfers, and an rclone mount on
`~/ProtonDrive` makes the files available in Nautilus until Proton ships its
own Linux client. Both need a one-time sign-in; see
[docs/proton-drive.md](docs/proton-drive.md) and ADR-0033.

## Music CDs

`rip-cd` rips a CD with whipper and files it into `~/Music` with beets,
including MusicBrainz tags, cover art, synced lyrics (embedded and as `.lrc`
sidecars through `music-lrc`; plain lyrics are timed from the audio with
`music-lrc-align`, and `music-lrc-check` checks borrowed timing), genres and
the AccurateRip result per track (`music-riptag`); `music-sync` copies the
library and the rip logs to Proton Drive. The drive offset is set once per
drive;
see [docs/music.md](docs/music.md) and ADR-0034.

The CD collection is also kept in Anytype, which `anytype-cd` and the
Anytype MCP server in Claude Code read and change through the desktop app's
local API; see [docs/anytype.md](docs/anytype.md) and ADR-0035.

## Mail

[Hylki](docs/mail.md) is the managed mail client, installed as a Flatpak and
reachable with `Mod3+M`. It reads the Proton account through the Bridge below
and Google accounts through GNOME Online Accounts; see ADR-0010.

## Proton Mail Bridge

The package manifest records `protonmail-bridge-core`. Chezmoi enables the
package-provided `protonmail-bridge.service` for the systemd user session, so
Bridge starts automatically after login. The repository does not copy the
service unit; package updates remain authoritative for its implementation.

Proton credentials, Bridge account configuration, generated certificates, and
mail-client passwords remain machine-local. Log in once with
`protonmail-bridge-core` before deploying the dotfiles. After deployment, check
the service with:

```fish
systemctl --user status protonmail-bridge.service
```

## Dutch and English spelling

The package manifest includes the shared spelling prerequisites. After a fresh
installation, follow [the spelling setup guide](docs/spelling.md) to install and
verify them. This provides Dutch and US English dictionaries for supporting
applications; it does not automatically select both languages in every app.
Application-specific spelling preferences are not yet managed.

## Bootstrap

Clone over HTTPS so a fresh machine does not need an SSH key:

```fish
git clone https://github.com/MaikaiMa/cachyos-dotfiles.git "$HOME/Projects/dotfiles"
cd "$HOME/Projects/dotfiles"
```

Review the repository, then validate and preview the source tree:

```fish
./tests/validate.sh
./scripts/bootstrap.sh --dry-run --no-pager
```

These are POSIX `sh` scripts and can be run directly from Fish because their
shebang selects `sh`. If an explicit Fish command is preferred, use
`fish tests/validate.fish`; do not invoke `fish tests/validate.sh`.

When the source tree contains reviewed configuration, apply it explicitly. It
also installs, with sudo, the logind drop-in that makes a short power-key
press suspend (niri's own handling is disabled for niri-wm/niri#2233; see
[ADR-0021](docs/adr/ADR-0021-let-logind-handle-the-power-key.md)). On a Z13
this one command also completes the rear-window setup:

```fish
./scripts/bootstrap.sh
```

The first bootstrap also renders `~/.config/chezmoi/chezmoi.toml` with the
repository's source directory, so plain chezmoi commands work afterwards:

```fish
chezmoi status
chezmoi diff
```

Deployment still goes through `scripts/bootstrap.sh`, which passes the source
explicitly and handles the Z13 steps.

Before adding existing live Niri files, compare them with the proposed
chezmoi source and make a small, reviewed migration. Do not copy credentials,
machine-specific display data, or other personal data into this repository.

## Ongoing maintenance

Edit files in this repository, validate them, and inspect the dry-run before
requesting a live apply. The completion checklist and the division between
automatic and machine-level checks are documented in
[the maintenance guide](docs/maintenance.md).
