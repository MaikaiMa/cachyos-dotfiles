# Architecture decision records

ADRs document durable, system-wide technical decisions before they are
implemented. Name them sequentially as `ADR-NNNN-short-title.md` and keep
superseded records intact; a later ADR should reference the earlier one.

Each ADR includes status, date, context, decision, consequences, and
alternatives considered.

## Decisions

- [ADR-0001: Use chezmoi for dotfile management](ADR-0001-use-chezmoi-for-dotfile-management.md)
- [ADR-0002: Use Noctalia for dynamic Niri colors](ADR-0002-use-noctalia-for-dynamic-niri-colors.md)
- [ADR-0003: Reproducible bilingual spelling](ADR-0003-reproducible-bilingual-spelling.md)
- [ADR-0004: Sync the Z13 window color with Noctalia](ADR-0004-sync-z13-window-color-with-noctalia.md)
- [ADR-0005: Layer Noctalia audio glow behind the bar](ADR-0005-layer-noctalia-audio-glow-behind-bar.md)
- [ADR-0006: Use a Noctalia dashboard plugin](ADR-0006-use-a-noctalia-dashboard-plugin.md)
- [ADR-0007: Start Noctalia as a systemd user service](ADR-0007-start-noctalia-as-a-systemd-user-service.md)
- [ADR-0008: Manage application configuration selectively](ADR-0008-manage-application-configuration-selectively.md)
- [ADR-0009: Scope package manifests to the CachyOS profile baseline](ADR-0009-scope-package-manifests-to-the-cachyos-profile.md)
- [ADR-0010: Adopt Hylki as mail client via Flatpak](ADR-0010-adopt-hylki-as-mail-client-via-flatpak.md)
- [ADR-0011: Declare Noctalia plugins and show updates in the bar](ADR-0011-declare-noctalia-plugins-and-show-updates-in-the-bar.md)
- [ADR-0012: Use GNOME Keyring and 1Password for secrets](ADR-0012-use-gnome-keyring-and-1password-for-secrets.md)
- [ADR-0013: Replace Noctalia with DankMaterialShell and repository-owned Quickshell surfaces](ADR-0013-replace-noctalia-with-dms-and-quickshell-surfaces.md)
- [ADR-0014: Replace SDDM with greetd running the repository-owned Quickshell greeter](ADR-0014-replace-sddm-with-greetd-and-the-quickshell-greeter.md)
- [ADR-0015: Use the DMS greeter under greetd and keep the DMS lock screen](ADR-0015-use-the-dms-greeter-under-greetd-and-keep-the-dms-lock-screen.md)
- [ADR-0016: Mirror Nautilus stars into the DMS wallpaper folder](ADR-0016-mirror-nautilus-stars-into-the-dms-wallpaper-folder.md)
- [ADR-0017: Use Ghostty as the terminal](ADR-0017-use-ghostty-as-the-terminal.md)
- [ADR-0018: Use Neovim with LazyVim as the terminal editor](ADR-0018-use-neovim-with-lazyvim-as-the-terminal-editor.md)
- [ADR-0019: Merge DMS plugin settings as desired state](ADR-0019-merge-dms-plugin-settings-as-desired-state.md)
- [ADR-0020: Use stock niri with squeekboard and detach-gated rotation for tablet use](ADR-0020-use-stock-niri-with-squeekboard-and-detach-gated-rotation.md)
- [ADR-0021: Let logind handle the power key](ADR-0021-let-logind-handle-the-power-key.md)
- [ADR-0022: Add a Steam Big Picture session with gamescope-session-cachyos](ADR-0022-add-a-steam-big-picture-session-with-gamescope-session-cachyos.md)
- [ADR-0023: Own the greeter session list and hand Steam over to Niri](ADR-0023-own-the-greeter-session-list-and-hand-steam-over-to-niri.md)
- [ADR-0024: Replace DMS Spotlight with Vicinae and add Handy dictation](ADR-0024-replace-dms-spotlight-with-vicinae-and-add-handy-dictation.md)
- [ADR-0025: Guard system updates with a helper behind the DMS updater](ADR-0025-guard-system-updates-with-a-helper-behind-the-dms-updater.md)
- [ADR-0026: Local-first writing tools with Ollama, Claude on request](ADR-0026-local-first-writing-tools-with-ollama-and-claude-on-request.md)
- [ADR-0027: Own the bar and panels in Quickshell, keep DMS as the service layer](ADR-0027-own-the-bar-and-panels-in-quickshell-with-dms-as-service-layer.md)
- [ADR-0028: Own the notification daemon in the bar for the Niri session](ADR-0028-own-the-notification-daemon-in-the-bar-for-the-niri-session.md)
- [ADR-0029: Structure the own bar: primitives, service helpers and qs imports](ADR-0029-structure-the-own-bar-primitives-service-helpers-and-qs-imports.md)
- [ADR-0030: Manage online accounts with the standalone app and route its notification](ADR-0030-manage-online-accounts-with-the-standalone-app-and-route-its-notification.md)
- [ADR-0031: Use Proton Pass for private secrets and the SSH agent](ADR-0031-use-proton-pass-for-private-secrets-and-the-ssh-agent.md)
- [ADR-0032: Route links to a private or work browser with an own URL router](ADR-0032-route-links-to-a-private-or-work-browser-with-an-own-url-router.md)
- [ADR-0033: Use the Proton Drive CLI and an rclone mount until the official client](ADR-0033-use-the-proton-drive-cli-and-an-rclone-mount-until-the-official-client.md)
- [ADR-0034: Rip CDs with whipper and beets into a local library synced to Proton Drive](ADR-0034-rip-cds-with-whipper-and-beets-into-a-local-library-synced-to-proton-drive.md)
- [ADR-0035: Use Anytype through its local API for the CD collection](ADR-0035-use-anytype-through-its-local-api-for-the-cd-collection.md)
