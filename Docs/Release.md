# Native releases and Homebrew

The [test workflow](../.github/workflows/test.yml) runs on pushes to `main`, pull
requests and manual dispatches. It checks the dashboard types, frontend tests,
Swift tests, generated API and Python tests on macOS (`macos-26`) and Linux x86-64
(Ubuntu 24.04, using the official `swift:6.4-noble` container). It creates no release builds or artifacts.

Only version-tag pushes trigger the [binary release workflow](../.github/workflows/release.yml).
It builds and tests macOS ARM64/x86-64 and Linux ARM64/x86-64 distributions,
uploads artifacts and publishes a GitHub release after all four platforms pass.

## Build locally

Use Swift 6.4, Node 26+, Python 3 and Git on the matching native platform:

```sh
npm ci --prefix Frontend
npm test --prefix Frontend
npm run build --prefix Frontend
swift test
python3 -m unittest discover -s Scripts/tests -p 'test_*.py'
sh Scripts/package-release.sh macos-arm64
```

Select `macos-x86_64`, `linux-arm64` or `linux-x86_64` on those hosts. Cross builds
are rejected. The script validates the generated API, builds the release binary,
packages the dashboard and configuration template, tests the extracted archive
outside the checkout, checks library linkage and writes an archive checksum and
dependency report under `dist/`.

Archive names follow the tap's contract:
`aelab-VERSION-PLATFORM.tar.gz`. Each archive contains:

```text
bin/aelab
bin/libswiftCompatibility*.dylib (when required on macOS)
public/index.html
public/assets/...
config/aelab.example.json
VERSION
BUILD
README.md
LICENSE
```

Publishing also adds `aelab-VERSION-dashboard.tar.gz`, the `public` directory taken from the Linux archive, with its checksum. Source builds without npm download it.

macOS builds target Sonoma (14) or newer. They use the system Swift runtime and
bundle any required Swift compatibility libraries beside the executable (including
`libswiftCompatibilitySpan.dylib` with current toolchains). Packaging rewrites
those references to `@loader_path`, removes build-machine runtime search paths,
normalizes bundled library install names, and applies/verifies ad hoc signatures.
Linkage checks inspect every architecture in universal libraries and reject other
non-system dependencies.

Linux builds use Swift 6.4 on Ubuntu 24.04 with `--static-swift-stdlib`; users need no
Swift installation. The release workflow repeats the package smoke test in a
plain Ubuntu 24.04 container with Python (test harness only), libcurl, libstdc++
and CA certificates. Missing libraries or dynamic Swift runtime dependencies
fail the build. Review the published `.dependencies.txt` reports before changing
the runtime baseline; Linux binaries target glibc 2.39 or newer.

The package smoke test checks version/build/help, interactive first-run setup,
configuration-template discovery, dashboard HTML and built assets, authenticated
login, preserved credentials/configuration on restart and foreground shutdown.
It invokes the executable through a command symlink, uses a temporary runtime
home, supplies no asset path and removes build tools
from PATH. It does not register or restart real user services.

## Publish a release

The initial native release uses `0.2.1`, matching `VERSION`. Move the existing
`0.2.1` tag to the reviewed release commit before pushing it; no published release
assets exist for that tag yet. For subsequent releases, choose a new stable numeric
version, commit the version change and push its matching tag. Tags must equal
`VERSION` exactly, without a `v` prefix. Repository Actions must have permission
to write release contents.

All four native jobs must pass before publication. The workflow verifies each
archive checksum, combines them into `SHA256SUMS`, uploads through a draft and
then publishes. Existing published releases are never overwritten; an interrupted
upload leaves a draft that can be retried. Review test CI results and verify a
local package before pushing a release tag.

## Add the first Homebrew formula

The tap is `tadija/tap` in the sibling `homebrew-tap` repository. After publishing
the first complete native release, add `Formula/aelab.rb` using the real asset
URLs and SHA-256 values. Use the same four-platform selection as its existing
formulae, with these AELab-specific requirements:

- Formula and executable name: `aelab`; homepage: `https://github.com/tadija/aelab`;
  license: MIT.
- Require macOS Sonoma (14), not the agents' Ventura baseline. Reject Linux glibc
  versions below 2.39 and document system runtime libraries from the dependency
  reports.
- Install `bin`, `public` and `config` together under `libexec`, then expose the
  command with `bin.install_symlink libexec/"bin/aelab"`. Keep bundled compatibility
  libraries beside the executable. This preserves resource
  discovery through Homebrew's command symlink. No Swift, Node or Python build
  dependency is needed.
- Document system OpenSSH for SSH hosts, system OpenSSL for daemon setup and
  tmux on hosts using persistent sessions; Git enables project branch discovery.
- Keep runtime data at `~/.aelab` (or the user's `--home` / `AELAB_HOME`). Never
  initialize a runtime home or register services during formula installation.
- Check version/help, isolated `init` and the installed template/assets. Exercise
  the packaged server in integration CI. No agent CLI or Ollama is required.
- Add `"aelab": ("aelab", "aelab")` to `Scripts/update-formulae.py`'s `PROJECTS`,
  its updater tests/README release row, and the platform/linkage checks and formula
  CI. Adjust the platform checker for AELab's newer macOS baseline.

The daily tap updater can maintain subsequent releases using `SHA256SUMS`; it
requires an existing formula and all four published archives. Do not register
AELab before the initial release is complete: the updater validates all products
before writing any changes.

AELab's user services save executable and dashboard paths through
`HOMEBREW_PREFIX/opt/aelab`, so subsequent starts follow the active keg. The opt
link is used only if it resolves to the running executable's keg. Checkout and
manual installations keep their existing launch behavior. This covers the
standard Homebrew layout with `Cellar` and `opt` beneath the same prefix.

Homebrew upgrades do not restart AELab-managed processes. Stop a foreground server
before upgrading; for a background server, upgrade and rerun
`aelab server --service` to update its definition and restart it. Use
`aelab daemon --service` for a daemon, repeating any custom home/settings. Avoid
removing an old keg while its server is still using dashboard assets. AELab's
`cleanup` command manages only manual installations, not Homebrew kegs. A separate
Homebrew `service do` definition is unnecessary for initial support.

Once the formula is merged, installation will be:

```sh
brew install tadija/tap/aelab
aelab server
# Optional background operation:
aelab server --service
```

The first tagged release and tap formula are required before these commands are
available. Existing source installation remains supported.
