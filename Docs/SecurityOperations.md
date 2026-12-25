# Security operations

## Authentication availability

Login and password confirmation share one gate: at most one hash runs at a time, with at least one second between admissions. Failed verification backs off exponentially to 60 seconds. Existing authenticated API reads and terminal traffic do not hash passwords and remain available during throttling. An unauthenticated attacker can delay new sign-ins or unlocking; restrict network access to the administrator's trusted network. The matrix overlay is a UI lock, not session revocation.

Sessions slide for 30 days on renewal, capped at 90 days from sign-in. At the absolute deadline a fresh login is required. Logout removes that browser session; password change/reset invalidates all sessions and credential-owned terminals. There are at most 32 live sessions. For administrator recovery run `aelab --home HOME reset` locally (see `aelab help reset` for the interactive command), then restart the server to clear any in-memory throttle. Never remove password verification or expose a remote throttle-reset endpoint.

## Daemon renewal and revocation

Use a maintenance window and private sibling directories on the same filesystem. The daemon reads certificates and bearer tokens at startup; replacing files while it is running does not revoke established connections. Treat the pairing file as a secret. Renew before the 365-day certificate expires; renewal rotates BOTH the certificate/key and bearer token. Initialization refuses an existing home by design.

1. Record the existing endpoint, bind address, service definition and central host name. Restrict access to the host during the change. Create the candidate with `aelab --home /private/daemon-next daemon init --endpoint https://HOST:1984 --bind ADDRESS`. If preparation fails, keep the running home and retry with a fresh candidate. Do not delete the working credentials.
2. Stop the daemon through its existing service manager, or terminate and wait for its owned foreground process. Confirm it has exited: stopping closes all existing authenticated connections. Move `/private/daemon` to `/private/daemon-backup`, then move `/private/daemon-next` to `/private/daemon`. Keep permissions at directory 0700 and key/pairing 0600. Keep the original service path unchanged.
3. Start the daemon. Export a NEW file using `aelab pairing --home /private/daemon --output /private/pairing-new.json`. Transfer privately to each central server and run `aelab --home CENTRAL pair EXISTING_HOST_ID --file /private/pairing-new.json`; test `status EXISTING_HOST_ID` and a terminal. Use the existing host ID (for example `laptop` for display name `Laptop`), rather than creating another host; re-pairing preserves its display name and curated settings.
4. Verify an old pairing cannot connect, and a new certificate paired with the old token is rejected. Remove stale pairing copies and protected backups after acceptance. A compromised credential must never be restored.

If activation fails before acceptance, stop the new process and restore the backup directory, then restart and verify the previous pairing. This restores old trust as well as availability; use rollback only for routine renewal. During compromise response keep the daemon stopped/restricted until new credentials work. Expired old credentials cannot restore connectivity: prepare a fresh candidate locally, transfer its pairing and pair again. Never disable certificate validation, change the system clock, or extend an expired certificate.

`python3 Scripts/tests/daemon-lifecycle-smoke.py` exercises failed preparation, staged replacement, independent old token/certificate rejection, expired-certificate rejection by both Python and Swift TLS clients, application pairing recovery after replacing expired credentials, and stopped rollback on disposable loopback hosts. Real service managers and physical remote hosts require the acceptance record in [Acceptance](Acceptance.md).

## Audit retention and outcome semantics

Audit storage retains an active 1 MiB JSONL file and four numbered archives (newest `.1`), plus a stable private lock file. New entries rotate before crossing the limit; an entry larger than the limit is rejected. Existing oversized files rotate on the next append and age out over four rotations. Files are 0600; symlinks, hard links and nonregular active/lock files are refused. The separate lock serializes writers across stores/processes and rotation. Include all five log files in backups if longer retention is required; monitor disk and log-write failures. Audit records are operational records, not a durable transactional journal or tamper-proof evidence.

A failed `requested` audit prevents execution. A failure at a completion audit returns HTTP 500 with code `action_may_have_executed`, or the equivalent CLI/WebSocket message: inspect the target state before retrying. It does not convert the action into an execution failure or automatically repeat it. Execution errors and dropped connections may themselves leave partial effects. Read status/logs/configuration to reconcile before issuing another mutation. Audit files are flushed to the kernel but do not promise power-loss durability.

## Dependency updates and triage

All third-party workflow actions use full commit revisions. When updating workflow actions, Swift packages or npm dependencies, review the upstream release, compare the old/new action commit and its permissions, keep the human-readable version comment, and run the matching verification tier before merging. Do not replace pins with moving tags.

`python3 Scripts/scan-dependencies.py` queries OSV for the exact versions in both lockfiles, including transitive and development dependencies (SwiftURL normalized repository paths and npm package names). Branch-only Swift pins are queried by commit. The CI dependency scan fails on findings or incomplete network results. Results show advisory IDs and affected dependencies without executing packages. Review advisory applicability, upgrade the smallest safe dependency range, regenerate the lockfile with its native package manager and verify. Do not silently suppress a finding; any temporary exception needs an issue with an owner, justification and expiry and an explicit reviewed implementation. The database may have incomplete Swift coverage; a clean scan is not a guarantee. CI logs are the failure reports.

Scanner identity follows the [OSV ecosystem schema](https://ossf.github.io/osv-schema/) and SwiftURL advisory names such as [this Swift advisory record](https://osv.dev/vulnerability/GHSA-9m44-rr2w-ppp7). The initial lockfile scan found [Vite GHSA-p4f5-76q4-ffq7](https://osv.dev/vulnerability/GHSA-p4f5-76q4-ffq7); the locked Vite version was upgraded to the patched 7.3.8 release.
