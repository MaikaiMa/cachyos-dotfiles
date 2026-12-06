# Proton Drive

Proton Drive is reached two ways until Proton ships its own Linux client with
sync; see [ADR-0033](adr/ADR-0033-use-the-proton-drive-cli-and-an-rclone-mount-until-the-official-client.md).

- `proton-drive`, the official CLI, for scripted and reliable transfers.
- An rclone mount on `~/ProtonDrive`, so Nautilus and every other application
  can browse and open the files. This backend is community-built and marked
  experimental by rclone; use the CLI when a transfer matters.

Both need their own sign-in once. Neither is done by bootstrap.

## The CLI

`proton-drive-cli-bin` installs `/usr/bin/proton-drive`. Sign in through the
browser; the session is kept in GNOME Keyring:

```fish
proton-drive auth login
```

Common commands; paths on Drive start at `/my-files`:

```fish
proton-drive filesystem list /my-files
```

```fish
proton-drive filesystem upload ./reports/* /my-files/Reports --conflict-strategy skip
```

```fish
proton-drive filesystem download /my-files/Reports ./backups
```

`proton-drive` without arguments opens an interactive shell, `--json` gives
machine-readable output, and `proton-drive help` lists the rest, including
sharing. The CLI has no sync or mount; `proton-drive auth logout` signs out.

## The mount in Nautilus

`proton-drive-mount.service` mounts the rclone remote `proton:` on
`~/ProtonDrive`. Chezmoi enables it for the user session, but it stays
inactive until that remote exists, so create it once:

```fish
rclone config
```

Choose `n` for a new remote, name it exactly `proton`, pick `protondrive` as
storage, enter the Proton user name, choose `y` to type the password, and
enter the current 2FA code when asked. With two-password mode, set the
mailbox password under the advanced options. Leave the 2FA secret key empty:
the code is only needed at this step, and storing the secret would let
anyone with the file log in.

`rclone config` only saves the answers; it does not log in. The first real
login happens on first use and needs a fresh 2FA code, while the code typed
during configuration has expired by then. Log in once by hand with the
current code from your authenticator, replacing `123456`:

```fish
rclone lsd proton: --protondrive-2fa 123456
```

This lists the top-level folders and stores the session in `rclone.conf`
(the `client_*` keys), so later starts no longer ask for 2FA. If
`rclone.conf` still has a `2fa = ...` line, delete it: that code has
expired and would be sent again on the next full login.

Then start the mount:

```fish
systemctl --user daemon-reload; and systemctl --user start proton-drive-mount.service
```

After that it mounts at every login, once NetworkManager reports a
connection: the unit waits up to 15 minutes for one. A FUSE mount inside the home folder
shows up in the Nautilus sidebar on its own; bookmark `~/ProtonDrive` if it
does not. Files are cached in `~/.cache/rclone` while they are open, so
editing in place works.

### When the mount fails

The mount does not restart itself: a failed login does not fix itself, and
retrying it makes Proton block the account for unusual activity. Instead,
`proton-drive-login.service` runs and sends a notification:

| Notification | Cause | Click |
| --- | --- | --- |
| Proton Drive needs a 2FA code | the saved session expired (`422 ... /auth/v4/2fa`) | Enter code |
| Proton Drive rejected the password | the password changed | none; update the remote with `rclone config` |
| Proton Drive is not mounted: no network | still offline after 15 minutes | Retry |
| Proton Drive is not mounted, with the last error | anything else | Retry |

"Enter code" opens a small floating window that asks for the current 2FA
code, logs rclone in and starts the mount; it allows three codes. The same
prompt works from any terminal:

```fish
proton-drive-login
```

### Things to know

- `~/.config/rclone/rclone.conf` holds the Proton password, obscured but not
  encrypted, readable only by you. It is machine-local and never belongs in
  this repository.
- When the notification is not enough, read the mount's log:

```fish
journalctl --user -u proton-drive-mount.service -n 50
```

- rclone cannot set modification times on Proton Drive and does not see
  changes made elsewhere until the directory listing expires (five minutes).
- Stop the mount with `systemctl --user stop proton-drive-mount.service`;
  remove it for good with `systemctl --user disable proton-drive-mount.service`
  after removing the unit from this repository.

## When the official client arrives

Proton has announced a Linux desktop client with sync. When it is out, try
it, and if it works in Nautilus, remove the rclone unit, its enable link,
`proton-drive-login` with its unit, test and window rule, and the `rclone`
and `fuse3` entries, and supersede ADR-0033.
