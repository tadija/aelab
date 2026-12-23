# aelab

A self-hosted web interface and CLI for your personal lab. Manage hosts, projects, services and browser terminals across local, SSH and optional daemon connections from one central instance. SSH hosts need no aelab installation.

A single [Swift](https://www.swift.org/) executable provides the CLI, [Hummingbird](https://hummingbird.codes) server and optional host daemon, with a web interface built using [Svelte](https://svelte.dev), [TypeScript](https://www.typescriptlang.org) and [xterm.js](https://xtermjs.org). The CLI works independently of the web interface and launches the server or daemon in the foreground or as a background service.

## Features

- Projects, shared tools, enabled per host; per-host themes and a responsive grid of cards.
- systemd, launchd, Docker and Compose status, logs and lifecycle controls.
- Browser shells, pinned terminals and persistent tmux sessions, with deep links, clipboard, custom colors, file dropping and screenshot pasting.
- [Matrix rain](Frontend/src/matrix-rain/README.md) from the logo, or a password-gated privacy screen from Lock.
- Configuration forms, a validated configuration editor, and a host directory picker.
- Admin login, SSH keys/agent authentication, strict host verification, paired TLS daemons and audit records.

## UI

<details>
  <summary>watch the video</summary>
  <video src="https://github.com/user-attachments/assets/b16ed74d-02a5-4e45-8e5a-23d031b1b5df" controls width="100%"></video>
</details>

<table>
  <tr>
    <td width="25%"><a href="https://github.com/user-attachments/assets/e7b377ad-67da-48f8-b26b-eebb986f0a4f"><img src="https://github.com/user-attachments/assets/e7b377ad-67da-48f8-b26b-eebb986f0a4f" width="200" alt="Screenshot 1"></a></td>
    <td width="25%"><a href="https://github.com/user-attachments/assets/56cb961f-8b4d-4bff-be71-809eac0f3efe"><img src="https://github.com/user-attachments/assets/56cb961f-8b4d-4bff-be71-809eac0f3efe" width="200" alt="Screenshot 2"></a></td>
    <td width="25%"><a href="https://github.com/user-attachments/assets/177dfa62-983c-477a-bd53-75742c047853"><img src="https://github.com/user-attachments/assets/177dfa62-983c-477a-bd53-75742c047853" width="200" alt="Screenshot 3"></a></td>
    <td width="25%"><a href="https://github.com/user-attachments/assets/20db665b-b115-4d9b-902a-5a59af08a0fa"><img src="https://github.com/user-attachments/assets/20db665b-b115-4d9b-902a-5a59af08a0fa" width="200" alt="Screenshot 4"></a></td>
  </tr>
  <tr>
    <td width="25%"><a href="https://github.com/user-attachments/assets/906149df-3dfe-4d5e-a0dc-df518dadecfc"><img src="https://github.com/user-attachments/assets/906149df-3dfe-4d5e-a0dc-df518dadecfc" width="200" alt="Screenshot 5"></a></td>
    <td width="25%"><a href="https://github.com/user-attachments/assets/38f016c8-af35-4058-8ea7-255fab488fba"><img src="https://github.com/user-attachments/assets/38f016c8-af35-4058-8ea7-255fab488fba" width="200" alt="Screenshot 6"></a></td>
    <td width="25%"><a href="https://github.com/user-attachments/assets/b997d200-5a3a-4557-8ed0-8a30e963db07"><img src="https://github.com/user-attachments/assets/b997d200-5a3a-4557-8ed0-8a30e963db07" width="200" alt="Screenshot 7"></a></td>
    <td width="25%"><a href="https://github.com/user-attachments/assets/d63970fd-e512-4737-b8f9-2dbd268a5d90"><img src="https://github.com/user-attachments/assets/d63970fd-e512-4737-b8f9-2dbd268a5d90" width="200" alt="Screenshot 8"></a></td>
  </tr>
</table>

## Install and run

Install with [Homebrew](https://brew.sh) on macOS or Linux:

```sh
brew install tadija/tap/aelab
aelab server
```

Set your admin password in the terminal on first start.
Open <http://localhost:2108> and sign in. Stop with Ctrl+C, or use
`aelab server --service` to run in the background.
Update with `brew update && brew upgrade aelab`, then restart aelab.

Precompiled packages need no build tools. See [installation](Docs/Installation.md)
for supported platforms, native downloads, runtime requirements and service setup.

## Build from source

Bring Swift 6.4, Node 26+, Python 3 and Git:

```sh
git clone https://github.com/tadija/aelab.git
cd aelab
./.ae server
```

Use `./.ae install` to install the command and dashboard. See
[source installation](Docs/Installation.md#build-from-source) for build options,
custom paths and updates.

## CLI

```sh
aelab hosts
aelab status dev
aelab tmux dev
aelab tty dev --project aelab
aelab service status dev web
aelab help tty
```

Browser terminals display [program status](Docs/ProgramStatus.md) from tools that emit OSC 7501, including progress and requests for input.

Before installation, use `./.ae` in place of `aelab`. See `aelab help` for configuration, diagnostics, pairing and service actions.

## Tests

```sh
npm ci --prefix Frontend
python3 Scripts/verify.py fast
```

Use `runtime`, `transports` or `all` for explicit integration tiers. See
[Verification](Docs/Verification.md) for prerequisites and CI coverage, and the
[contributor guide](Docs/Contributing.md) for architecture and test selection.

## Documentation

- [Installation and configuration](Docs/Installation.md)
- [Release packaging and Homebrew integration](Docs/Release.md)
- [Configuration example](Docs/Config/aelab.example.json)
- [Daemon hosts](Docs/Daemon.md)
- [Specification and roadmap](Docs/Specification.md)
- API reference: `/api/docs` on your running instance

---

`done for fun`
