# Secrets

Three layers replace the macOS keychain: [GNOME
Keyring](https://wiki.gnome.org/Projects/GnomeKeyring) as the Secret Service
(`org.freedesktop.secrets`) for application tokens, Proton Pass for private
passwords and the SSH key, whose CLI `pass-cli` runs the SSH agent, and
1Password with its CLI `op` for work secrets. See
[ADR-0012](adr/ADR-0012-use-gnome-keyring-and-1password-for-secrets.md) for
the layers and [ADR-0031](adr/ADR-0031-use-proton-pass-for-private-secrets-and-the-ssh-agent.md)
for the split between Proton Pass and 1Password.

`Mod3+P` opens Proton Pass and `Mod3+Shift+P` opens 1Password;
`Mod+Shift+Space` opens the Proton Pass quick access in Vicinae (see
[docs/launcher.md](launcher.md#proton-pass-quick-access)) and
`Mod+Shift+Alt+Space` 1Password's own quick access. Space binds are the
search launchers: the modifier says what is searched, Shift means passwords
and Ctrl bookmarks.

## Application secrets

GNOME Keyring is started and unlocked by PAM at login through
`pam_gnome_keyring.so` (`auth` and `session`, with `auto_start`) in
`/etc/pam.d/greetd`, the repository-owned `system/pam.d/greetd` installed by
`scripts/setup-greetd.sh` (see [docs/greeter.md](greeter.md)); SDDM's stack
carried the same lines before ADR-0015. The keyring data lives in
`~/.local/share/keyrings/login.keyring`.
It unlocks with the login password, so it changes whenever that does.
GNOME Online Accounts tokens (used by Hylki for Google Mail, see
[docs/mail.md](mail.md)) and the `gh` token used by `dot_gitconfig`'s
credential helper both live here.

Inspect stored secrets from a terminal with `secret-tool` (package
`libsecret`):

```fish
secret-tool search --all xdg:schema org.gnome.OnlineAccounts
```

## SSH

The managed user service `proton-pass-ssh-agent.service` runs
`pass-cli ssh-agent start` on `~/.ssh/proton-pass-agent.sock`. The agent
serves every SSH key item in the Proton Pass vaults and refreshes them every
hour. `~/.ssh/config` is managed and points every host at it, and
`environment.d/10-ssh-agent.conf` exports `SSH_AUTH_SOCK` for the whole
systemd user session, so GUI applications and other services see the same
agent as an interactive shell. This takes effect at the next login; a unit
started after the file changed can pick it up sooner with
`systemctl --user daemon-reload`.

The agent needs a logged-in CLI. Log in once; the login opens a browser for
the Proton sign-in and two-factor step, and the session is kept until logout:

```fish
pass-cli login
```

`environment.d/10-ssh-agent.conf` also sets `PROTON_PASS_LINUX_KEYRING=dbus`,
so the CLI keeps its encryption key in GNOME Keyring. With the default, the
kernel keyring of the terminal's login session, the service cannot read the
key and logs the CLI out. Until the login exists the service exits and retries
every 30 seconds, and `ssh` finds no key. Do not set a CLI session lock (`pass-cli session create-lock`): with a
lock the agent stops refreshing its keys. Switch the SSH agent off in the
1Password app, so only one agent holds a socket.

Verify the service and that the agent lists the key:

```fish
systemctl --user status proton-pass-ssh-agent.service
```

```fish
ssh-add -l
```

## Git commit signing

Commits and tags are signed with the Ed25519 key from Proton Pass through the
agent above, using Git's default `ssh-keygen` (`gpg.format = ssh`,
`commit.gpgsign` and `tag.gpgsign` both on). The committed `allowed_signers`
file lets `git log --show-signature` verify signatures locally without
contacting GitHub; it keeps the retired RSA key from 1Password so older
commits still verify.

Showing as "Verified" on GitHub needs a one-time step beyond this repository:
add the same public key on GitHub as a **Signing key** (Settings, SSH and
GPG keys, New SSH key, key type "Signing Key"). The authentication key entry
most accounts already have does not make commits verified by itself.

Signing asks for no confirmation; a commit fails when the agent is not
running or the CLI is logged out.

Print the public key to compare it with what is registered on GitHub and in
`allowed_signers`:

```fish
ssh-add -L
```

Identity (`user.name`, `user.email`) is deliberately not managed here and
stays configured per repository; the principal in `allowed_signers` is the
GitHub-provided noreply address for that identity, not a personal email.

## 1Password CLI for work

"Integrate with 1Password CLI" is enabled in the app's Developer settings.
The first use per account needs an explicit sign-in:

```fish
op signin
```

After that, `op read` and `op run` provide secrets to commands without
writing them to disk. Two accounts are configured, so pick one explicitly
rather than relying on whichever is default:

```fish
op signin --account webbio.1password.eu
```

## Machine-local state

Keyring contents, the Proton Pass app and CLI sessions, the agent socket,
1Password's own data (`~/.config/1Password`, `~/.1password`), and the `op` CLI
configuration (`~/.config/op`) are machine-local and never managed or
committed. The public signing keys committed in `chezmoi/dot_gitconfig` and
`chezmoi/dot_config/git/allowed_signers` are public by design; the matching
private key never leaves Proton Pass.
