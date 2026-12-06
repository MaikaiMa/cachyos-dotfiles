# ADR-0033: Use the Proton Drive CLI and an rclone mount until the official client

- Status: Accepted
- Date: 2026-12-06

## Context

Proton Drive is the private cloud storage, next to Proton Pass (ADR-0031)
and Proton Mail through Bridge. A command-line client is required; access
from Nautilus is wanted.

Proton released an official Drive CLI for Linux in June 2026 (`proton-drive`,
built on Proton's Drive SDK). It signs in through the browser, keeps its
session in the Secret Service, and lists, uploads, downloads and shares. It
has no sync engine and no mount. Proton's Linux desktop client with sync is
announced but unreleased and undated.

Nautilus can only show Proton Drive through a filesystem mount. The options
are rclone's `protondrive` backend, which is in the official repositories but
community-built, reverse-engineered from Proton's clients and marked
experimental, and several young AUR FUSE clients with one or two votes.

## Decision

Install the official CLI from the AUR package `proton-drive-cli-bin`, which
repackages Proton's checksummed release binary. Proton does not publish it in
the Arch repositories.

Mount the rclone remote `proton:` on `~/ProtonDrive` with the managed user
unit `proton-drive-mount.service`, wanted by `default.target`. The unit:

- skips itself through `ExecCondition` until the remote exists, so a fresh
  machine does not fail or log in before `rclone config` is done;
- runs `rclone mount` as `Type=notify` with `--vfs-cache-mode full`, so
  applications can edit files in place, and with the backend's metadata
  cache off, as the rclone docs require for a mount;
- waits up to 15 minutes for `nm-online` before mounting, because a user
  unit cannot order itself after the system's `network-online.target`;
- does not restart itself, because rapid repeated logins make Proton block
  the account for unusual activity and a failed login does not fix itself.
  `OnFailure=` starts `proton-drive-login.service`, whose helper reads the
  failed invocation's log and notifies: an expired session offers a 2FA
  prompt in a floating Ghostty window that logs rclone in and starts the
  mount; other failures offer a retry.

The rclone configuration and its credentials stay machine-local and out of
the repository. The CLI remains the tool for transfers that matter.

## Consequences

- Two separate sign-ins: `proton-drive auth login`, and `rclone config`
  followed by one manual `rclone lsd` with a fresh 2FA code, because the
  wizard stores answers without logging in (observed on first setup).
- A mount that drops during the session stays down until the notification's
  retry is clicked; there is no silent recovery.
- Recognising an expired session depends on rclone's error text
  (`/auth/v4/2fa`); if rclone changes it, the helper falls back to the
  generic notification with a retry.
- `rclone.conf` contains the Proton password obscured, not encrypted. 2FA
  still protects the account as long as the 2FA secret is not stored there.
  rclone's config encryption is not used: the unattended unit would need a
  password command, whose behaviour on an unencrypted config is not verified.
- The mount can break when Proton changes its API or rclone's backend loses
  its maintainer; Nautilus access is then gone until a fix, while the CLI
  keeps working.
- No changes made elsewhere are pushed to the mount; listings refresh after
  the directory cache expires.

## Alternatives considered

- **Community FUSE clients from the AUR** (`proton-drive-fs`,
  `proton-drive-for-linux`): more features, such as files on demand and a
  tray, but very young with few users, and they would hold the Proton login
  and decryption keys. Rejected for now.
- **CLI only**: reliable, but no Nautilus access. Rejected because file
  manager access is wanted.
- **Waiting for the official client**: no date given. This decision is meant
  to be superseded once it ships; see `docs/proton-drive.md`.
