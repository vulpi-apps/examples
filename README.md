# Vulpi examples

Headless, testable example applications for [Vulpi](https://github.com/vulpi-apps/vulpi).
No example opens a GUI, window, or webview. Each runs against local mocks
or pure logic, so it works with no display.

## Maturity — honest status

All examples: **Implemented and unit tested (headless only), not released.**
They mirror the public contracts of vulpi v0.1.0 (`vulpi.runtime`
MockBackend, `vulpi.ipc` Router, `vulpi.capabilities` deny-by-default)
with local code, because Vulpi has no root `v.mod` and importing it needs
a `~/.vmodules/vulpi` setup. They do not import or link real Vulpi, a
native window, or a webview, and they are not integration tested against
a live Vulpi app. When Vulpi ships an installable module layout, the
mocks should be replaced by the real modules.

| Example | What it shows | Tests |
|---|---|---|
| [minimal](minimal/) | Smallest lifecycle: init, window, webview, load, show, run, teardown | `minimal/main_test.v` |
| [multi-window](multi-window/) | Runtime MockBackend creating and destroying 2 windows | `multi-window/main_test.v` |
| [markdown-editor](markdown-editor/) | Pure markdown-to-HTML subset converter (no GUI editor) | `markdown-editor/markdown_test.v` |
| [ipc-echo](ipc-echo/) | Router dispatch of `echo`, gated by deny-by-default capabilities | `ipc-echo/main_test.v` |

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
