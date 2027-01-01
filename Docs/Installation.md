# Installation and configuration

## Homebrew

```sh
brew install tadija/tap/aelab
aelab server
```

First start adds localhost, enables the supported tools it finds
(`codex`, `claude`, `agy`, `pi`, `opencode`) and asks for a new administrator password, twice, in your terminal.
Open <http://localhost:2108> and sign in. Stop with Ctrl+C. Use `--home PATH` and
`--port PORT` to choose a runtime home and port. Add `--service` to run in the
background; see [service management](#background-services).

### Platforms and runtime requirements

Precompiled packages include the executable and dashboard. No checkout, Swift,
Node or Python is required.

| Platform | Architectures | Runtime requirements |
| --- | --- | --- |
| macOS | ARM64, x86-64 | Sonoma (14) or newer; bundled Swift compatibility libraries |
| Linux | ARM64, x86-64 | Ubuntu 24.04 or compatible glibc 2.39+ system; libcurl, libstdc++ and CA certificates |

Install Linux runtime libraries with your distribution's package manager, for example:

```sh
sudo apt-get install libcurl4t64 libstdc++6 ca-certificates
```

SSH hosts need system OpenSSH. Persistent sessions need tmux on the selected host;
daemon setup needs system OpenSSL. Git enables project branch discovery.

## Native archives

Download the matching platform archive from [releases](https://github.com/tadija/aelab/releases)
and verify it against the published `SHA256SUMS`. Extract it with `bin`, `public`
and `config` together, keeping any compatibility libraries beside the executable.
Run `bin/aelab server` from any directory. The same platform/runtime requirements
apply. See [release packaging](Release.md) for archive contents and verification.

## Build from source

Bring Swift 6.4, Python 3 and Git, plus Node 26+ with npm if you change the dashboard:

```sh
git clone https://github.com/tadija/aelab.git
cd aelab
./.ae server
```

`./.ae server` builds and starts aelab at <http://localhost:2108>, using `~/.aelab` by default. First run adds localhost and asks for an administrator password. Options: `--configuration debug|release`, `--home PATH`, `--port PORT`. Stop with Ctrl+C before pulling updates and running again. Existing configuration and credentials are preserved. Release is the default; `--configuration debug` adds debug builds and frontend sourcemaps.

For faster local development alongside a running instance, use `./.ae dev`. It defaults to a `debug` build, port `2109` (or `AELAB_PORT`), cookie name `aelab_dev` (via `AELAB_COOKIE_NAME`, so dev and prod sessions on `localhost` stay separate), and `./.dev-home` (copying `~/.aelab/config/aelab.json` and daemon pairings from `~/.aelab/state/daemons` on first run if present, while keeping dev admin credentials and state separate). Pass `--home PATH` or `--port PORT` to override. When running Vite directly (`npm run dev --prefix Frontend`), `AELAB_PORT` sets the backend proxy target (defaulting to `2108`).

`./.ae install` installs one `aelab` executable and the dashboard. Both macOS and Linux use `~/.local/bin` and `$XDG_DATA_HOME/aelab`, defaulting to `~/.local/share/aelab`. Only absolute XDG paths are honored. `--prefix PATH` overrides these with `PATH/bin` and `PATH/share/aelab`. Add the command directory to PATH, then use `aelab server`. Source-installed operation needs no checkout or build tools. Linux source builds still need the Swift runtime libraries. Updates require rebuilding and reinstalling. Installation always uses release builds and never edits shell files, enables services or elevates privileges.

Without npm, aelab downloads the finished dashboard of the release in `VERSION` and verifies its checksum. This needs that release’s Git tag and unchanged `Frontend` sources, so check out a release (for example `git checkout 0.2.3`); between releases, a changed dashboard needs npm. aelab checks this before building.

Builds are incremental by default. Frontend dependency and output caches live under `Frontend/node_modules/.cache/aelab`; unchanged assets are checked before reuse, and matching installations keep their active release. Changing dependency inputs or the Node/npm toolchain reinstalls dependencies; changing frontend inputs, build mode or Vite environment rebuilds assets. Generated API source keeps its timestamp when unchanged so Swift can reuse its build cache.

Use `./.ae install --clean`, `./.ae server --clean` or `./.ae daemon --clean` to clear Swift build products and rebuild. Server/install also force `npm ci` and the frontend build. Swift dependency downloads and npm's package cache remain reusable; runtime homes, credentials and installed releases are preserved.

Install the built command and dashboard, then launch from anywhere:

```sh
./.ae install
export PATH="$HOME/.local/bin:$PATH"
aelab server
```

Add the PATH line to your shell configuration. Stop a checkout-run server before
starting the installed one: they share the same runtime home by default.
Identical installations reuse the current release. Obsolete releases are pruned,
keeping current, one fallback and releases with open files. Run `aelab cleanup`
to clean an existing source installation; add `--prefix PATH` for a custom prefix.
Cleanup conservatively skips removal when `lsof` is unavailable and never manages
Homebrew kegs.

`./.ae daemon` builds only native executables, so daemon-only source installations
need no Node. Its first start requires `--endpoint https://HOST:1984`; later starts
reuse saved credentials. See [daemon setup and pairing](Daemon.md).

### Manual build and run

```sh
python3 Scripts/generate-api.py
swift build -c release
npm ci --prefix Frontend
npm run build --prefix Frontend
.build/release/aelab server
```

Hosting under `/aelab/`? Set `AELAB_BASE_PATH=/aelab`; see [URL prefixes](#url-prefix).

## Updates

For a Homebrew installation, stop the foreground process or
[its service](#background-services), then upgrade and restart:

```sh
brew update
brew upgrade aelab
aelab server # add --service to restart the background service
```

Homebrew manages the executable and dashboard. Configuration and credentials stay
in your runtime home. Background services follow Homebrew's stable `opt` path;
rerun `aelab server --service` after upgrading to restart with the new version.

For a source installation, stop the process or service, then return to your checkout:

```sh
cd aelab # wherever you cloned it
git pull
./.ae server
```

For a source-installed copy, replace the last line with:

```sh
./.ae install
aelab server # add --service to restart the background service
```

Use `daemon` instead of `server` on daemon hosts, and repeat your custom prefix, home, port and environment settings when applicable. Credentials and configuration stay put. `install` never starts or restarts either process.

## Where files live

Runtime data stays outside the installation and survives upgrades, rebuilds and reinstalls.

| Purpose | Default root | Override / notes |
| --- | --- | --- |
| Homebrew command and dashboard | `$(brew --prefix)/opt/aelab/libexec` | Homebrew links `aelab` into its `bin`; use `brew upgrade aelab` to update |
| Source-installed command | `~/.local/bin/aelab` | Add its directory to your shell's PATH; `install --prefix PATH` uses `PATH/bin/aelab` |
| Source-installed releases and dashboard | `~/.local/share/aelab` | Absolute `$XDG_DATA_HOME` uses `$XDG_DATA_HOME/aelab`; `--prefix PATH` uses `PATH/share/aelab` |
| Runtime data | `~/.aelab` | Configuration, credentials, state, daemon data, terminal uploads and service logs. `$AELAB_HOME` or `--home PATH` changes the runtime home |

## Background services

Add `--service` to either launch command, from the checkout or installed CLI:

```sh
aelab server --service
aelab daemon --endpoint https://HOST:1984 --service
```

First use prepares configuration and credentials before starting the process; server password setup stays interactive. Subsequent calls preserve credentials, update the generated definition and restart that service. Omit `--endpoint` after daemon setup. `--home PATH` selects the runtime home; the daemon defaults to `$AELAB_HOME/daemon`. `--port PORT` applies to the server. Neither `install` nor pairing starts a service.

Services run as your user without sudo. Linux uses a systemd user manager; macOS uses a LaunchAgent in the current GUI login session. For operation without an interactive login, configure Linux lingering or a system-wide service yourself. The generated defaults follow [systemd's service model](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html) and [Apple's user-agent model](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html).

Server definitions save the effective home, port, origin, bind address, URL prefix, dashboard path, PATH, any supplied SSH agent socket and `AELAB_SSH_CONFIG` override. Set `AELAB_ORIGIN`, `AELAB_BIND`, `AELAB_BASE_PATH` and a stable `SSH_AUTH_SOCK` before invoking `--service` if needed. Do not rely on a GUI service inheriting your terminal environment. Installed services follow the active installed release; checkout services reference that checkout, so keep it in place.

On Linux (replace `server` with `daemon` for that process):

```sh
systemctl --user status aelab-server.service
journalctl --user -u aelab-server.service -f
systemctl --user stop aelab-server.service
# Disable future login startup too:
systemctl --user disable aelab-server.service
```

Definitions live in `$XDG_CONFIG_HOME/systemd/user` (default `~/.config/systemd/user`). On macOS:

```sh
launchctl print "gui/$(id -u)/dev.aelab.server"
tail -f "$HOME/.aelab/logs/server.stderr.log"
launchctl bootout "gui/$(id -u)/dev.aelab.server"
# Disable future login startup too:
launchctl disable "gui/$(id -u)/dev.aelab.server"
```

LaunchAgents live in `~/Library/LaunchAgents/dev.aelab.{server,daemon}.plist`. macOS logs live under the selected runtime home: `logs/server.{stdout,stderr}.log` or `logs/daemon.{stdout,stderr}.log` (default daemon home `~/.aelab/daemon`).

Stop the relevant service before updating with `git pull` and `./.ae install`, then repeat `aelab server --service` or `aelab daemon --service` with your original settings. For checkout operation, stop, pull and repeat `./.ae server --service` or `./.ae daemon --service`. Repeating `--service` restarts the selected service, disconnecting its terminals; tmux sessions survive. A service-manager start confirms launch, not application readiness: check its logs/status if the URL is unavailable.

Generated definitions are marked and may be replaced by later `--service` calls. Unrelated files and symlinks are refused.

Manual system-wide server, proxy and container examples remain under [Packaging](Packaging). The built-in service commands do not modify those installations.

Dashboard sign-ins last 30 days. Activity in the dashboard or a terminal renews the login up to once an hour. Signing out, resetting the password, or restarting the server ends the login.

## Configuration and hosts

`$AELAB_HOME/config/aelab.json` is the source of truth. Schema `version: 1` keeps tools, execution paths and terminal buttons central. Hosts own projects/services and select enabled tool IDs. See [Configuration](Config/README.md) and [the example](Config/aelab.example.json).

Choose host transport explicitly: `local` executes as the server account; `ssh` uses keys/SSH agent authentication and verified host keys; `daemon` uses a paired direct TLS connection. See [Daemon hosts](Daemon.md) for on-host installation, pairing and service setup. Local hosts omit destination and port. Shared `paths` prepend literal absolute directories to PATH for discovery, commands and terminals. Project directories override tool working directories.

Names determine URL IDs. Renaming changes links; forms update enabled selections and service references together. The configuration icon opens the running instance’s main file as an editable tree, or as code with highlighting, line numbers, folding and wrapping. Writes are validated, atomic and revision-checked. Close and reopen an editor to load the latest file; closing unsaved edits asks for confirmation. Changes affect new operations immediately; reconnect terminals to apply host changes. Environment changes require a restart.

Drag handles, arrow keys and Move up/down controls reorder configured rows. Tool order is shared; project/service order belongs to each host. For shared tools, the rightmost × in enabled rows deletes the definition from all hosts only on an explicit local host, with confirmation. On remote hosts, × only disables that host’s selection. Discovery checkmarks toggle selections. Neither action deletes files or stops programs. Discovery filters show all candidates instead of enabled/configured entries. Tools must be available before enabling them; discovery never executes or installs them. Refresh appears within discovery views.

## Services

Linux/WSL uses systemd; macOS uses launchd. Service discovery combines a text search with the status filter; choose All statuses to search beyond running entries. Launchd discovery lists the caller’s bootstrap domain. Configure full targets such as `gui/502/com.example.agent` or `system/com.example.daemon`, using that host’s UID/domain. Set a `plist` path (absolute or `~/`) to allow Stop and reloading after unload. Start/restart uses kickstart; Stop unloads the job. Optional `logFiles` provides application logs; otherwise Logs shows launchd lifecycle messages. Privileged lifecycle actions require explicit, scoped `sudo -n` permission; reads never elevate.

Docker/Compose uses the host user’s default context unless the host’s configuration-only `dockerContext` selects another. aelab never starts the engine or changes saved contexts. Compose actions operate existing stacks; they do not build, deploy or recreate them. Running/reachable indicates native state, not application health.

### Services needing sudo

User unit selects the connected account’s systemd user manager (`systemctl --user`), rather than system services. Usually leave sudo off for these: sudo changes the account and can target root’s user manager instead.

Use sudo adds `sudo -n` only to Start, Stop and Restart. It never asks for or stores a password; Status and Logs keep the connected account’s permissions. For a Linux system service, an administrator can use `sudo visudo -f /etc/sudoers.d/aelab` on that host to grant just the required commands. For example, adapting the account, systemctl path and unit:

```sudoers
operator ALL=(root) NOPASSWD: /usr/bin/systemctl --no-ask-password start -- example.service
operator ALL=(root) NOPASSWD: /usr/bin/systemctl --no-ask-password stop -- example.service
operator ALL=(root) NOPASSWD: /usr/bin/systemctl --no-ask-password restart -- example.service
```

Then enable Use sudo for that service and use its dashboard actions. Without noninteractive permission, the action fails with the host’s error. aelab does not change sudoers or service permissions.

## Projects and terminals

Creating a project creates its directory when missing. Its title opens a shell, or creates/attaches its tmux session when tmux is turned on in the project form. Project tool buttons use that directory. An optional tool `altArguments` list replaces normal arguments when you hold Alt while clicking its launch option; eligible options display ALT while the key is held. For example, use `"arguments": []` and `"altArguments": ["resume"]` to choose between a new Codex session and resume. YOLO uses an explicitly configured bypass preset, appended to either argument list; standalone tools use their default directory or ask you to choose one from the host directory picker.

Mouse-wheel scrolling in the TTY scales with the wheel delta. Normal shell history scrolls at three times the browser-reported distance. Mouse-aware programs such as tmux receive more wheel steps on larger turns, up to twelve per event.

The hostname menu opens temporary shells/tools or explicit tmux sessions. Pinning retains the current native terminal through browser disconnects; numbered dashboard shortcuts reopen it. Native pins and tmux shortcuts survive logout and subsequent logins. Signing out disconnects that login’s tabs; sign back in to resume. A password reset clears pins. Native shell pins end on server shutdown; tmux pins keep their shortcuts across server restarts. tmux sessions survive server restarts. Session rows support rename and confirmed deletion; renaming changes their URLs.

Terminals inherit the host’s Terminal background, foreground and font from the host form. Fonts must be installed on the device whose browser you use; otherwise the default monospace font appears. Click `cwd` to save a directory-specific override, or `host` to reset it. Theme/tint are remembered per host in the browser; section expansion lives separately in `state/sections.json`.

Ctrl+C copies selected text and otherwise interrupts. Cmd+C and Ctrl+Shift+C also copy. Hold Option on macOS or Shift elsewhere to select when tmux captures the mouse. Clipboard controls require browser permission.

The terminal key bar uses the shared `ttyButtons` array. For example: `[{"key":"ctrl-c","label":"Stop"},{"key":"reload-tty","label":"Redraw"}]`. First-run initialization seeds it from the example; omission or `[]` hides all buttons. See the example and specification for supported keys. Changes apply to newly opened terminal pages.

## Files in terminals

Drop files into a tty, or paste a screenshot with your normal paste shortcut. The Paste key-bar button also supports clipboard images where the browser permits it. Upload up to ten files at a time, each at most 20 MiB. A small progress indicator offers cancellation; ordinary terminal input and output continue during transfer.

Files are saved privately under `~/.aelab/uploads` on the terminal's execution host, including SSH and daemon hosts. Aelab pastes each quoted absolute path separately without pressing Enter. The running program decides how to use it: supporting AI tools can create native image attachments, while shells receive ordinary file paths. Uploaded bytes never go into the PTY.

Completed files remain available across tab closure, pinning, tmux and server restarts. Remove them from the host when no longer needed. Failed or cancelled incomplete transfers and the central temporary spool are cleaned up. Directory dropping is not supported.

## Version

`aelab --version` prints the release and a short commit ID, such as `0.2.1 (abc123d)`. Use `--build` for the full commit hash. Both flags also work with `./.ae` without building. The dashboard footer shows the server's release and build; hover for the full hash.

To prepare a release, edit root `VERSION`, rebuild/install, and tag it as `X.Y.Z` without a `v` prefix; see [release maintenance](Release.md). Builds embed VERSION and the checkout's Git HEAD, including direct `swift build` builds. Installed programs never need Git or the checkout. Configuration-schema and daemon-protocol versions are separate.

For source archives without Git metadata, provide an optional `BUILD` file containing the full commit hash. This file is ignored by Git. Without either source, the build ID is `unknown`. Docker builds accept the hash explicitly:

```sh
docker build --build-arg AELAB_BUILD="$(git rev-parse HEAD)" -f Docs/Packaging/Dockerfile .
```

## Security and packaging

Keep runtime files private. Passwords use salted PBKDF2 hashing; `aelab reset` revokes sessions. Mutations require exact Origin and CSRF checks. Terminal tickets are owner-bound and single-use; audit excludes secrets and terminal contents.

Environment options: `AELAB_HOME`, `AELAB_PORT`, `AELAB_BIND`, `AELAB_ORIGIN`, `AELAB_PUBLIC` and optional `AELAB_SSH_CONFIG`. The default bind is 127.0.0.1. Use an exact HTTPS origin behind a reverse proxy for remote browser access.

`Docs/Packaging/` provides opt-in systemd, proxy and container templates. The service template assumes a `--prefix /usr/local` installation. Use a dedicated account with protected SSH keys or a supervised agent socket; services do not inherit an interactive agent. Run `aelab doctor` under that identity. Container-local execution targets the container; use SSH for other hosts and avoid mounting the Docker socket by default.

Authenticated API documentation is at `/api/docs`. Its contract lives in `Docs/openapi.json`; embed updates with `python3 Scripts/generate-api.py`. `--check` verifies route coverage and synchronization. See [Verification](Verification.md) for test coverage and manual acceptance.

## URL prefix

To serve `https://lab.example.com/aelab/`, set these on the server:

```sh
AELAB_ORIGIN=https://lab.example.com
AELAB_BASE_PATH=/aelab
```

The origin excludes the path. The base path defaults to `/`; nested prefixes work, and no frontend rebuild is needed. All HTTP and terminal WebSocket routes, assets, API docs and cookie paths use the prefix. Restart after changing it. The reverse proxy must preserve the path—use Caddy `handle`, not `handle_path`:

```caddy
lab.example.com {
    @aelab path /aelab /aelab/*
    handle @aelab {
        reverse_proxy 127.0.0.1:2108
    }
}
```

The backend redirects `/aelab` to `/aelab/`. Its health endpoint becomes `/aelab/health`. Authentication keeps exact Origin and CSRF checks; the base path does not change daemon endpoints.

A server keeps its dashboard assets for its lifetime. After backend or frontend changes, stop it and run `./.ae server` again so both use the same build.

Click the aelab title on the login page or dashboard, or the logo circles on terminal pages, for Matrix rain that dismisses immediately with Escape or a rain click. The dashboard’s logo circles open a color picker for the selected host’s tint, which can also be edited in the host form. The dashboard’s **Lock** button shows a UI-only Matrix rain privacy overlay. Press Escape or click the rain to toggle the password form. The key button opens password changing: enter the current password and confirm a new one (12+ characters). Changing the password invalidates existing logins and pins, like a local password reset. All open terminals, background polling and API/WebSocket traffic continue unchanged; password confirmation only dismisses the overlay. The existing login cookie and session expiry remain unchanged. **Exit** performs the normal sign-out and temporary-terminal cleanup.
