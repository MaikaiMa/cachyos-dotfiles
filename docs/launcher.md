# Launcher and dictation: Vicinae and Handy

Vicinae is the launcher, a Raycast-like hub with root search, clipboard
history, emoji, quicklinks, and Raycast-store extensions. Handy is offline
push-to-talk dictation. They replace DMS Spotlight and its registry plugins.
Why, what they replaced, and the acceptance checks are recorded in
[ADR-0024](adr/ADR-0024-replace-dms-spotlight-with-vicinae-and-add-handy-dictation.md).

## What runs

| | Vicinae | Handy |
| --- | --- | --- |
| Package | AUR `vicinae-bin` | AUR `handy-bin` |
| Started by | the packaged `/usr/lib/systemd/user/vicinae.service` (`vicinae server --replace`) | the repository's `~/.config/systemd/user/handy.service` (`handy --start-hidden`) |
| Enabled through | `niri.service.wants/vicinae.service` | `niri.service.wants/handy.service` |
| Settings | `~/.config/vicinae/settings.json`, which imports the managed `dotfiles.json` (see "Colours and glass"); data in `~/.local/share/vicinae` | `~/.local/share/com.pais.handy/settings_store.json` (unmanaged); models and logs in the same directory |

Both units follow the pattern of `dms.service` and Ghostty: they start with
the Niri session and stop with it, and they do not start in the Steam
session. Vicinae's launcher is a layer-shell surface, so it needs no Niri
window rule; its settings window is an ordinary window on the current
workspace. Vicinae requests blur itself, and the existing
`honor-xdg-activation-with-invalid-serial` debug option lets the windows it
opens take focus. `Terminal=true` applications open in Ghostty through
`~/.config/xdg-terminals.list`; see
[docs/terminal.md](terminal.md#terminal-for-vicinae).

## Keys

| Key | Command | Does |
| --- | --- | --- |
| `Mod+Space` | `vicinae toggle` | Open or close the launcher. |
| `Mod+V` | `vicinae vicinae://launch/clipboard/history?toggle=true` | Open or close the clipboard history. |
| `Mod+D` | `handy --toggle-transcription` | Start dictation; press again to stop and type the text into the focused window. |
| `Mod+E` | `vicinae vicinae://launch/core/search-emojis?toggle=true` | Open or close the emoji picker. |
| `Mod+G` | `vicinae vicinae://launch/@josephschmitt/store.raycast.gif-search/search?toggle=true` | Open or close GIF search (the Raycast-store `gif-search` extension, installed from Vicinae's store; not managed by the repository). Store extensions are addressed as `@<author>/<install directory>`, here `@josephschmitt/store.raycast.gif-search`. |
| `Mod+Shift+Space` | `vicinae vicinae://launch/@maikel/proton-pass-quick-access/quick-access?toggle=true` | Open Proton Pass quick access: the repository's own extension in `extensions/vicinae-proton-pass`. See [Proton Pass quick access](#proton-pass-quick-access). |
| `Mod+Shift+Alt+Space` | `1password --quick-access` | Open 1Password's quick access for the work vault (ADR-0031). |
| `Mod+Ctrl+Space` | `vicinae vicinae://launch/@maikel/raindrop-launcher/search?toggle=true` | Open the Raindrop.io bookmark launcher: the repository's own extension in `extensions/vicinae-raindrop`. See [docs/bookmarks.md](bookmarks.md). |
| `Mod+I` | `vicinae vicinae://launch/@maikel/writing-tools/writing-tools?toggle=true` | Open Writing Tools for the selected text: the repository's own extension in `extensions/vicinae-writing`, built into `~/.local/share/vicinae/extensions/writing-tools`. See [docs/writing.md](writing.md). |

Handy types with `wtype` on Niri (recorded in `packages/pacman.txt`). The
`Mod+D` bind only reaches a running Handy: when none runs, the same command
starts Handy with its window open instead of recording, and the next press
records. Handy's own shortcut recorder is not used; Niri owns the shortcut.
The unit sets `HANDY_DISABLE_UPDATER=1`, so Handy does not offer its own
updates; `paru` updates it like any other AUR package.

DMS no longer records the clipboard: the managed
`modify_clsettings.json` keeps `disabled` set in
`~/.config/dms/clsettings.json`, so Vicinae is the only
clipboard history. Screenshot binds still copy to the clipboard; DMS does
that with its own process.

## Proton Pass quick access

`Mod+Shift+Space` opens the repository's own extension
`extensions/vicinae-proton-pass`, built by `scripts/build-vicinae-extensions.sh`
into `~/.local/share/vicinae/extensions/proton-pass-quick-access`. It replaces
1Password's quick access for the private vault (ADR-0031) and reads everything
through `pass-cli`, so the CLI must be logged in (see
[docs/secrets.md](secrets.md#ssh)).

The list holds every active item of every vault. Items that belong to the
active app come first: for Zen the domain of the active tab, for other apps
the window's application name. Without a match, or once you type, it is the
plain list. Reading the tab needs the
[Vicinae Browser Integration](https://addons.mozilla.org/addon/vicinae/)
add-on in Zen; with several Zen windows open the tab is ambiguous and no
suggestion is shown.

| Key | Action |
| --- | --- |
| `Enter` | Show the item's actions as a list, without any item data |
| `Shift+Enter` | Open the login's website |
| `Ctrl+B` | Open the same actions as a menu |
| `Ctrl+P` | Filter the list by item type (Vicinae's search filter) |
| `Ctrl+X` | Primary copy |
| `Ctrl+Shift+X` | Secondary copy |
| `Ctrl+Alt+X` | Tertiary copy |
| `Ctrl+R` | Refresh the items |

What the copy keys copy depends on the item type. The primary copy exists for
every type and always does something, at worst report that the field is
empty; a later field that is empty has no action, and its key then does
nothing. The exception is a custom item without text fields, which has no copy
action; a custom field holding a one-time code is not offered. A custom field
is matched by position and name at the moment of the copy, so after an edit on
another device it reports empty instead of copying a different field until
the list is refreshed.

| Type | `Ctrl+X` | `Ctrl+Shift+X` | `Ctrl+Alt+X` | Only in the action list |
| --- | --- | --- | --- | --- |
| Login | username, or the email when there is none | password | one-time code | |
| Alias | alias address | | | |
| Note | note text | | | |
| Wi-Fi | password | network name | | |
| Credit card | card number | security code | expiration date | cardholder name, PIN |
| Identity | full name | email | phone | address |
| SSH key | public key | | | |
| Custom | first field | second field | third field | the other fields |

Vicinae decides part of this. Its launcher passes `Ctrl+A`, `Ctrl+C`,
`Ctrl+V` and `Ctrl+Z` straight to the search field (a fixed list in
`launcher-window.cpp`), so no action can use them, and unmodified keys such as
the arrows are always text input. In every action panel it binds `Enter` to
the first action and `Shift+Enter` to the second, hiding the second action's
own shortcut; the extension puts the website there, or Refresh for an item
without one. The Proton Pass app cannot open a given item, so the extension
has no action for it; `Mod3+P` opens the app. The private key of an SSH key
item is never offered: it is served by the SSH agent.

Everything is copied as concealed, so nothing from Proton Pass reaches the
clipboard history. The list opens from a cache with titles, login usernames,
vault names, URLs and the names of the copyable fields only. Building that
list needs `pass-cli item list --show-secrets`, because without it pass-cli
returns titles only; the secrets in that output stay in memory while it is
parsed and are never stored. A copied value is read again from `pass-cli` at
the moment of the action. The list refreshes in the background each time it
opens and only re-renders when something changed; a copy stops a refresh that
is still running, so the copy does not wait for it. The extension forces
`PROTON_PASS_LINUX_KEYRING=dbus` for its `pass-cli` calls, because a call with
the default kernel keyring logs the CLI out.

## Colours and glass

Vicinae follows the wallpaper colours like Ghostty and Neovim, and its window
uses the same translucent glass as the DMS popups.

- **Colours:** the `vicinae_theme` matugen template
  (`chezmoi/dot_config/matugen/templates/vicinae-theme`) renders the theme
  `dms` to `~/.local/share/vicinae/themes/dms.toml` on every wallpaper or
  theme change; Vicinae takes a theme's id from the file name. It is based
  on upstream's `extra/matugen.toml`. The background is `surface_container`,
  the same colour as the Ghostty background, with `surface_container_high`
  for the footer, buttons and grid tiles. Orange, yellow and cyan have no
  Material role and come from Vicinae's own `vicinae-dark` or
  `vicinae-light` theme, which the file inherits; upstream derived them with
  Qt's `lighter()` below 100, which darkens them instead. The file is
  generated, so chezmoi ignores it.
- **Glass:** `chezmoi/dot_config/vicinae/dotfiles.json` sets the theme for
  light and dark mode, `launcher_window.opacity` `0.85` (DMS
  `popupTransparency`), `material` `blur` and `rounding` `16` (DMS
  `cornerRadius`). The blur comes from Niri's `ext-background-effect`
  protocol, like the DMS blur; a `layer-rule` for the `vicinae` namespace in
  `cfg/rules.kdl` turns `xray` off, as for the DMS layers.
- **Settings file:** Vicinae rewrites `settings.json` whenever a setting is
  changed in its GUI, and keys in that file win over imported files. The
  managed `modify_settings.json` therefore keeps every key Vicinae writes,
  adds `./dotfiles.json` to `imports` (a relative import is resolved next to
  `settings.json`), and removes the keys `dotfiles.json` owns: the theme
  names and the three `launcher_window` values above. That is the
  merge-desired-keys approach of ADR-0019; it is safe here because Vicinae
  watches `settings.json` and reads it from disk before every write.

To change the opacity or rounding, edit `dotfiles.json` and apply it with
chezmoi; Vicinae watches the file and applies it live. A theme or window
value chosen in the Vicinae settings window lasts until the next apply,
which removes it from `settings.json` again, and a theme choice also until
the next wallpaper change.

Vicinae only rescans its theme directory when a file is added or removed,
and matugen rewrites `dms.toml` in place. The template's post hook therefore
runs `vicinae theme set dms`, which rescans and reloads the current theme;
it does nothing when Vicinae is not running and never starts it. Do not use
`systemctl --user reload vicinae.service`: the unit's `ExecReload` sends
`SIGHUP`, which Vicinae does not handle, so it quits and the unit restarts
it only after 60 seconds.

When the theme `dms` does not exist yet, Vicinae keeps the theme it has
(`vicinae-dark` at startup), and a later `theme set dms` reloads that theme
instead of switching. After the first apply, render the theme and restart
Vicinae once:

```fish
dms ipc call wallpaper set (dms ipc call wallpaper get)
systemctl --user restart vicinae.service
```

Check the rendered file:

```fish
head -n 12 ~/.local/share/vicinae/themes/dms.toml
```

## Installing

Install both packages; `vicinae-bin`'s install script also loads the
`uinput` module and gives the snippet helper permission to read input
devices:

```fish
paru -S --needed vicinae-bin handy-bin
```

Apply the dotfiles as described in the [maintenance guide](maintenance.md),
then start both for the current session (a new login does the same):

```fish
systemctl --user daemon-reload
systemctl --user start vicinae.service handy.service
```

Check that both run:

```fish
systemctl --user status vicinae.service handy.service
```

The Niri binds take effect on the config reload that the apply triggers.

## Removing the old DMS plugins

`scripts/dms-restore-plugins.sh` installs what `dms/plugins.lock.json` lists
but never removes anything, so the ten former launcher plugins stay installed
on a machine that had them. Remove them once, then restart DMS so the bar
and the plugin list reload:

```fish
for id in commandRunner converter dankGifSearch dankLauncherKeys dankTranslate emojiLauncher obsidianSearch personalDictionary svglSearch webSearch
    dms plugins uninstall $id
end
dms-reset
```

Their old settings stay in `~/.config/dms/plugin_settings.json`
and do nothing; DMS's old clipboard history stays in
`~/.cache/dms/clipboard` until it is deleted by hand.
`translate-shell` and `xdg-utils` are no longer recorded; remove
`translate-shell` with `paru -Rns translate-shell` if nothing else uses it
(`xdg-utils` is a dependency of other packages and stays).

## First start

Handy:

1. Open its window from the tray icon in the bar, or run `handy` (which
   raises the running instance).
2. Pick a model: Parakeet V3 (fast, multilingual including Dutch) or a
   Whisper model. Handy downloads it once; transcription then stays offline.
3. Leave the paste method on the Linux default ("direct", typing the text)
   and set the typing tool to `wtype` if it is not detected automatically.
4. Leave Handy's own "launch at startup" off: the unit starts it, and Niri's
   session also runs XDG autostart entries, which would start a second
   process.

Vicinae:

1. Open it with `Mod+Space`. The first start indexes files and uses a lot of
   CPU for a while.
2. Open the settings (`Ctrl+,`) and switch off telemetry under General; it
   is on by default.
3. Explore the built-in commands (clipboard history, emoji, files,
   quicklinks) and the Raycast store for extensions such as a GIF search.

## Acceptance checks

The setup is accepted when all of these work over a few days of normal use:

- [ ] `5m to km` and `5km in m` give the answer in the root search, without
      a prefix.
- [ ] An emoji is searched and pasted straight into the focused app.
- [ ] A clipboard-history entry (`Mod+V`) is pasted straight into the
      focused app.
- [ ] A GIF from a Raycast-store GIF extension lands in the focused app.
- [ ] File search finds a file in the home directory.
- [ ] Quicklinks with `{argument}` work for a folder, a web page, and a site
      search.
- [ ] Dictation works in Dutch and in English, into Zen and into Ghostty.
- [ ] Both stay fast and stable: no crashes, no noticeable delay when
      opening or typing, nothing alarming in the journal.

Check the journal for crashes and restarts with:

```fish
journalctl --user -b -u vicinae.service -u handy.service
```

## Rolling back

Revert the commit that introduced Vicinae and Handy with `git revert`,
review and apply the result with `./scripts/bootstrap.sh`, and restore the
former plugins with `./scripts/dms-restore-plugins.sh` (bootstrap runs it).
The revert does not delete live files on its own: remove
`~/.config/systemd/user/handy.service`, the two links in
`~/.config/systemd/user/niri.service.wants/`, `~/.config/xdg-terminals.list`,
and `~/.config/dms/clsettings.json` (or add them to
`chezmoi/.chezmoiremove` in the revert), then stop both services and remove
the packages:

```fish
systemctl --user stop vicinae.service handy.service
paru -Rns vicinae-bin handy-bin
paru -S --needed translate-shell xdg-utils
dms-reset
```

Record the reason in a new ADR that supersedes ADR-0024. The Vicinae and
Handy settings directories listed under "What runs" stay behind; delete
them by hand if they are not needed again.
