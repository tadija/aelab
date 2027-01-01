# Configuration

Start with `aelab init` and use [aelab.example.json](aelab.example.json) as a reference. Configuration lives at `$AELAB_HOME/config/aelab.json`; credentials, audit records and dashboard section state live in `state/`.

Schema `version: 1` defines shared `tools`, `paths` and `ttyButtons`. Projects use `dir` for their absolute path, for example `{"name":"aelab","dir":"/srv/aelab"}`. Each host owns its projects/services and lists the tool IDs enabled there. Definitions contain only a name; URL IDs are derived from it. Renaming changes links and forms update references together. Both forms and file editors validate changes and reject stale saves.

Shared `paths` prepend literal absolute directories to PATH on every host. A new configuration defines `codex`, `claude`, `agy`, `pi` and `opencode` and enables the installed ones on `localhost`; disable or delete them like any other tool, and enable ones installed later from Discovery. Existing configurations are left alone. Tool discovery checks executable availability without running candidates. Project directories override tool working directories.

Hosts select `local`, `ssh` or `daemon` explicitly. Daemon pairing adds a `daemon` connection UUID; private endpoint/certificate/token material stays in `state/daemons`, outside the main file. Use `aelab pair` as described in [Daemon hosts](../Daemon.md).

Keep keys, passwords and environment secrets out of configuration and version control. See [Installation](../Installation.md) for runtime settings.

Keys this version does not know are kept when you save, so a file edited by a newer version still loads after going back to 0.2.3 or later. `aelab config validate` lists them. Adding a new unknown key in an editor is refused, since it is probably a typo.
