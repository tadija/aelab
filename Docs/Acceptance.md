# Platform acceptance

Run these procedures on disposable accounts/hosts with dedicated runtime homes, never a production service. Record date, commit, OS build, architecture, service-manager version, browser/version, device, transport, expected/actual outcome, logs/screenshots and tester. Mark each row PASS, FAIL or NOT RUN; skipped work is not a pass. Re-run after changes to services, terminals, permissions or browser dependencies.

## Real user services

On Linux record `uname -a`, `systemctl --version` and `loginctl show-user "$USER"`; use an interactive user systemd session. On macOS record `sw_vers` and `uname -m`; use a signed-in GUI user launchd domain. See [Installation](Installation.md) for the supported service install/start commands. Use a dedicated account so default installation and service labels cannot collide with existing deployments.

1. Install the current package, initialize an isolated server home and daemon home, then start each with `--service` under the disposable account. Verify manager status, effective executable/home, private state/key permissions, listening address and logs. Verify a second start is refused and an unrelated preexisting service definition is never overwritten.
2. Authenticate, mutate a harmless configuration value, open a native terminal and a tmux pin. Restart through the real manager; confirm configuration persistence, expected native-shell loss and tmux-pin recovery. Log out/in or reboot the disposable host; verify the documented user-session startup behavior and any explicitly configured lingering policy.
3. Stop the service. Verify the listener and owned children exit, start again, and check logs. Exercise invalid configuration, occupied port and unreadable credentials: require a visible manager failure and diagnostic, then recover by fixing the cause and starting once.
4. Exercise renewal/revocation in [Security operations](SecurityOperations.md) through the same manager. Test failed candidate preparation and failed activation recovery. Confirm old connections close on stop, old pairings fail after replacement, and new pairing works from a separate host.
5. Remove only the disposable definitions using the documented manager uninstall procedure; verify no orphan processes/listeners. Delete the disposable account/VM and its credentials.

## Browser and mobile

Use a loopback/tunneled isolated server and disposable project/shell. Test current Safari and Firefox on macOS, Firefox on Linux, and physical iOS Safari/Android Chromium in portrait/landscape, recording exact versions and viewport/device. Chromium CI does not establish these results.

1. Sign in, reload a deep link, sign out, then sign in again. Check keyboard focus, labels, tab order and visible errors. Open a dialog, nested directory picker and unsaved configuration editor; Escape/backdrop closes only the intended layer and restores focus. Test touch dismissal and virtual keyboard resizing.
2. Open native and tmux terminals. Enter ASCII/Unicode, Ctrl+C, arrows, sticky modifiers, long output and mouse/wheel input. Resize/rotate with the software keyboard visible; text and key controls must remain reachable. Disconnect/reconnect and check output replay does not send old input. Pin, reload and unpin; retain the same live shell when supported.
3. Copy selection, paste text, deny clipboard permission, then use the browser paste fallback. Paste an image and drop a file where supported; check bytes, quoting, private permissions, progress/cancellation and explicit errors for unsupported clipboard capabilities. Never paste real secrets into fixtures.
4. Lock/unlock with correct/incorrect passwords; verify background shell continuity, rate-limit feedback, cross-tab lock state and separate Exit cleanup. Test offline recovery and logout while a terminal connects or uploads. No old request may populate a new login's UI.

## Result ledger

| Date / commit | Platform / browser / device | Scenario | Result | Evidence / tester |
| --- | --- | --- | --- | --- |
| 2026-12-21 / `eeaf505`, `3bab75d` | macOS 27.2.1 (26B131) arm64 / Brave bundle 156.1.98.60 | Automated loopback transport/browser fixtures; explicit terminal authorization | PASS | Agent-run local verification logs; not real service-manager acceptance |
| Pending | Real Linux systemd user manager | Service procedure | NOT RUN | Disposable host required |
| Pending | Real macOS GUI launchd user manager | Service procedure | NOT RUN | Disposable account required |
| Pending | Safari / Firefox / physical mobile | Browser procedure | NOT RUN | Browser/device acceptance required |

Automated local and CI fixture results are recorded in `.verification/` and CI artifacts. Replace pending rows with observed versioned results when these procedures are actually performed.
