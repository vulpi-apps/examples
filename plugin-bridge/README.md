# plugin-bridge

The first example that imports the **real** Vulpi modules instead of
local mocks. It registers the actual `vulpi.plugins.adapters` commands
(`fs`, `log`, `os`, `storage`, `i18n`, `http`) on a real `vulpi.ipc`
router, gates them with a deny-by-default `vulpi.capabilities`
permission set, and dispatches the same string payloads the webview
bridge and the JavaScript SDK use. No window or webview is opened; in a
real app the native bridge performs this dispatch for page calls.

## Setup

The `vulpi.*` modules must resolve. With the root-module layout you can
`v install --git https://github.com/vulpi-apps/vulpi`, or link the framework
checkout root into `~/.vmodules` once (idempotent, reversible with
`rm ~/.vmodules/vulpi`):

```bash
./setup.sh            # or: ./setup.sh /path/to/vulpi-apps/vulpi
```

CI does the same thing against the pinned `v0.13.0` tag of
[vulpi-apps/vulpi](https://github.com/vulpi-apps/vulpi).

## Run and test

```bash
v run plugin-bridge/
v test plugin-bridge/
```

The tests prove the granted commands round-trip through the real
adapters, that an ungranted command (`fs.list`) is denied, and that an
unknown command fails closed. The HTTP command uses an injected
offline fetcher; the native allowlist still decides which hosts pass.
