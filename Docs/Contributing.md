# Contributor architecture and trust boundaries

`Package.swift` builds one executable with four Swift modules. CLI parses local commands and manages installation; Core owns configuration, authentication, operations, transports and terminal state; Server exposes HTTP/WebSocket routes; Daemon hosts authenticated TLS command/PTY execution. `CProcessSupport` owns low-level process integration and the build plugin supplies version identity. `Frontend` is a separately built Svelte/TypeScript dashboard served from a startup snapshot of its assets.

## Ownership and authority

The central server is a single administrator control plane with authority to execute commands on configured hosts. Keep it on a trusted network with HTTPS outside loopback. HTTP sessions authorize access, Origin plus CSRF protect mutations, and terminal tickets are single-use and login-owned. Terminal pins belong to the credential revision, allowing reconnection across browser logins; password reset invalidates ownership. The matrix lock is a local UI overlay and intentionally preserves the authenticated session and shell. See [Security operations](SecurityOperations.md) before changing these policies.

All host operations resolve a configured host first, then enter `HostExecution` through local, SSH or daemon transports. Never accept a client-supplied destination or reuse a terminal/project/tool from a different host. SSH owns host-key verification, timeouts and process limits; daemon connections own strict certificate trust, bearer tokens and multiplexing limits. A daemon pairing is secret and stays outside the public/main config. Process cancellation and terminal cleanup must release only owned resources, never another user's tmux server or a system service.

`ConfigStore` serializes state and atomically writes private files. Every configuration edit supplies its read revision; a stale edit receives 409. The frontend `ConfigurationClient` queues changes and retries only small explicit mutations once after a conflict; full document edits need review. Keep the revision check through the final write. Pre-action audit failure prevents execution; post-action audit failure reports that execution may have occurred, requiring reconciliation rather than an automatic retry.

## Dashboard lifecycle

`App.svelte` owns reactive presentation and route selection. `requests.ts` owns request generations and cancellation, `configuration.ts` owns configuration ordering, `dashboardLifecycle.ts` owns polling/activity renewal and `refreshQueue.ts` ensures mutation refreshes follow in-flight polls. Logout/password changes invalidate requests and configuration state. Avoid introducing unowned intervals or allowing stale async replies into the next login.

`Terminal.svelte` owns xterm presentation, input and replay interpretation. `terminalConnection.ts` owns ticket acquisition cancellation and socket disposal, and `resources.ts` owns mounted timers/listeners. Reconnect acquires a fresh ticket; replayed output must not send input. Preserve pin identity, replay markers, OSC handlers, tmux prefix handling and upload aborts when editing the terminal. Cover teardown and late ticket responses with module tests and a real browser fixture.

## API contract and generated files

Edit route handlers in `Sources/Server` and the explicit contract in `Docs/openapi.json` together. Run `python3 Scripts/generate-api.py` to regenerate `Sources/Server/APIDocument.swift`; never hand-edit that embedding. `--check` verifies route coverage, schema references and synchronization. Keep error semantics and trust-boundary documentation aligned with behavior.

## Choose verification by the change

Run `npm ci --prefix Frontend`, then `python3 Scripts/verify.py fast` for unit, frontend, CLI and API-contract checks on every change. Run `runtime` for routes/auth/configuration/terminal lifecycle changes. Run `transports` for SSH/daemon, pin/replay, terminal uploads and process ownership; it includes runtime. `all` combines both. Use `python3 Scripts/scan-dependencies.py` after lockfile updates. [Verification](Verification.md) lists prerequisites, standalone focused fixtures and CI mapping.

Real service-manager and Safari/Firefox/mobile changes additionally need the versioned [acceptance record](Acceptance.md). A fixture pass is scoped to its OS/browser; record limitations without treating skipped platforms as passed. Keep commits focused, improve readability in touched concurrency code and include the observed checks and remaining acceptance in the change description.
