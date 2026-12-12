# Vulpi examples

Headless, testable example applications for [Vulpi](https://github.com/vulpi-apps/vulpi).
No example opens a GUI, window, or webview. Each runs against local mocks
or pure logic, so it works with no display.

## Maturity — honest status

All examples: **Implemented and unit tested (headless only), not released.**
Most mirror the public contracts of vulpi v0.1.0 (`vulpi.runtime`
MockBackend, `vulpi.ipc` Router, `vulpi.capabilities` deny-by-default)
with local code. The exceptions are `plugin-bridge` and `notes`, which
import the real `vulpi.*` modules through a `~/.vmodules/vulpi` link to
the vulpi repo root (see `plugin-bridge/setup.sh`) and are tested against
the actual modules, pinned to the vulpi v0.13.0 tag in CI. No example
opens a native window or webview. Vulpi ships an installable root module
layout (`v install --git https://github.com/vulpi-apps/vulpi`, root
module `vulpi.*` since v0.8.0); replacing the remaining mocks with the
real modules is a follow-up. Maturity stays at level 4 (unit tested,
headless only); live GUI is not verified.

| Example | What it shows | Tests |
|---|---|---|
| [minimal](minimal/) | Smallest lifecycle: init, window, webview, load, show, run, teardown | `minimal/main_test.v` |
| [multi-window](multi-window/) | Runtime MockBackend creating and destroying 2 windows | `multi-window/main_test.v` |
| [markdown-editor](markdown-editor/) | Pure markdown-to-HTML subset converter (no GUI editor) | `markdown-editor/markdown_test.v` |
| [ipc-echo](ipc-echo/) | Router dispatch of `echo`, gated by deny-by-default capabilities | `ipc-echo/main_test.v` |
| [plugin-bridge](plugin-bridge/) | Real `vulpi.plugins.adapters` commands on a real router, gated by capabilities (imports actual Vulpi modules, pinned to v0.13.0 in CI) | `plugin-bridge/main_test.v` |
| [notes](notes/) | Real `vulpi.runtime` notes app: `notes.save`/`notes.list` on MockBackend, persisted via the storage plugin, simulated-restart proof (headless only, live GUI not verified) | `notes/main_test.v` |

## Run and test

On this machine follow the local V rule: check `pgrep -a -x v` first, run
one V command at a time, with `VJOBS=1` under a 2 GiB scope.

```bash
pgrep -a -x v   # expect no output
systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 env VJOBS=1 v test minimal/
systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 env VJOBS=1 v run minimal/
```

Repeat with `multi-window/`, `markdown-editor/`, or `ipc-echo/`.

## License

MIT.
