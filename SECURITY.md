# Security policy

MAO is a set of technical experiments (an engine-independent core, a Godot lab, check tools). It has no released
product, no server and no user data yet, but a flaw in the code or in the tooling (for example a build script that
downloads and runs something unverified) is still worth reporting.

## Reporting a vulnerability

**Do not open a public issue or pull request for a security problem.** Report it privately through GitHub:
the repository's **Security** tab, then **Report a vulnerability** (GitHub private vulnerability reporting).

> **Owner action needed:** private vulnerability reporting must be enabled in the repository settings
> (Settings, Code security, Private vulnerability reporting). This file does not claim it is enabled; until the
> owner switches it on, the button is missing. If you cannot find it, open a public issue that says only
> "I need a private channel for a security report", with no details, and the owner will arrange one.

Please include what you found, where (file and line, or the command), how to reproduce it and what you think the
impact is. Expect an acknowledgement from a person, not a guaranteed time.

## Scope

- In scope: the code and scripts in this repository, including `scripts/build-windows.sh`,
  `labs/terrain-voxeltools/setup.sh` and the workflows in `.github/workflows/`.
- Out of scope: the third-party tools they download (Godot, the Voxel Tools addon): report those upstream.
- Supported versions: only the current `main`; there are no releases.

No licence is chosen for this repository, and reporting a problem does not change that.
