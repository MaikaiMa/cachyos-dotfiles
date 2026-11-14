# ADR-0031: Use Proton Pass for private secrets and the SSH agent

- Status: Accepted
- Date: 2026-11-14
- Amends: [ADR-0012](ADR-0012-use-gnome-keyring-and-1password-for-secrets.md)
  (its SSH agent, commit signing and private-password decisions move to Proton
  Pass; GNOME Keyring as the Secret Service is unchanged)

## Context

ADR-0012 made 1Password the single SSH agent, the commit signer
(`op-ssh-sign`) and the password manager. Private and work secrets have since
been split: Proton Pass is the private vault, 1Password holds work secrets.
The private GitHub account and its keys are outside the employer's scope.

The private SSH key is a new Ed25519 key that already lives in Proton Pass,
is registered on GitHub as both authentication and signing key, and is in use
on other machines through Proton Pass. It is the only SSH key this machine
needs; nothing work-related goes over SSH.

The Proton Pass desktop app has no SSH agent on Linux. The official Proton
Pass CLI (`pass-cli`) does: `pass-cli ssh-agent start` runs in the foreground,
serves every SSH key item it finds in the vaults on
`~/.ssh/proton-pass-agent.sock`, and refreshes them every hour. It uses the
CLI's own login, made once through the browser and kept until logout. Upstream
documents a systemd user unit for it, and warns that a CLI session lock stops
the agent from refreshing keys.

## Decision

Run `pass-cli ssh-agent start` as the managed systemd user service
`proton-pass-ssh-agent.service`, wanted by `default.target`, and make its
socket the only SSH agent: `environment.d/10-ssh-agent.conf` exports it for
the whole user session and `~/.ssh/config` points every host at it.

Store the CLI's local encryption key in GNOME Keyring
(`PROTON_PASS_LINUX_KEYRING=dbus`, exported session-wide from
`environment.d`). The default is the kernel keyring of the login session: the
service runs outside that session, cannot find the key, and forces a logout of
the CLI, which was observed on the first start.

Sign commits and tags with the Proton Pass key through that agent, using
Git's default `ssh-keygen` instead of `op-ssh-sign`. The committed
`allowed_signers` lists the Ed25519 key and keeps the retired RSA key, so
older signed commits still verify locally.

Install the CLI from the AUR package `proton-pass-cli-bin`, which repackages
the checksummed upstream release binary as `/usr/bin/pass-cli`; upstream only
offers a `curl | bash` installer and Homebrew. Record the desktop app
`proton-pass` from the CachyOS repository in the package manifest.

`Mod3+P` opens Proton Pass and `Mod3+Shift+P` opens 1Password.
1Password stays installed, with its CLI `op`, for work secrets; its quick
access keeps `Mod+Shift+Space` until a Proton Pass quick access exists.

## Consequences

- SSH and commit signing need a logged-in `pass-cli`. After a fresh install
  that is one `pass-cli login`; until then the service fails and retries, and
  `ssh` and `git commit` fail because the agent offers no key.
- Signing no longer asks for confirmation per session. That is deliberate: the
  laptop and the vault already have strict locking, and a prompt per use was
  one layer too many. Whether the agent itself ever prompts is not documented
  upstream and is verified on the machine.
- A CLI session lock (`pass-cli session create-lock`) must not be set, or the
  agent stops refreshing keys.
- The 1Password SSH agent should be switched off in the 1Password app; that
  toggle is not repository state. Work access through 1Password is untouched.
- The new socket reaches GUI applications and services only after the next
  login, as with ADR-0012.

## Alternatives considered

- **Keep the 1Password agent with the key imported there:** contradicts the
  private/work split and leaves the private key in the work vault.
- **`pass-cli ssh-agent load` into `gcr-ssh-agent` or OpenSSH `ssh-agent`:**
  works, but adds a second agent and a load step at every login instead of one
  service that refreshes itself.
- **Upstream `curl | bash` installer:** puts the binary outside pacman, so it
  is neither recorded in the manifests nor updated with the system.
- **`pass-cli ssh-agent daemon start` from the shell:** starts only in
  interactive shells and is not restarted when it dies.
