# Vulpi Examples

[![CI](https://github.com/vulpi-apps/examples/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/vulpi-apps/examples/actions/workflows/ci.yml)
[![Vulpi Release](https://img.shields.io/github/v/release/vulpi-apps/vulpi?include_prereleases&style=flat&color=EA580C&label=vulpi)](https://github.com/vulpi-apps/vulpi/releases/latest)

Reference desktop applications for [Vulpi](https://github.com/vulpi-apps/vulpi),
built against the real `vulpi.*` modules using the canonical
`build_app(backend runtime.Backend)` seam:

- Every `main.v` runs a real `runtime.WebviewBackend` (`WebKitGTK 4.1` on
  Linux, `WKWebView` on macOS, `WebView2` on Windows) serving assets
  from `vulpi://app/`.
- Every `*_test.v` runs headlessly against `runtime.MockBackend` so
  application logic, IPC routing, and capability policies run cleanly in
  any terminal or CI runner without a display.

## Reference applications

| Example | What it demonstrates | Tests |
|---|---|---|
| [minimal](minimal/) | Smallest `runtime.WebviewBackend` app serving `vulpi://app/index.html` + `app.ping` IPC | `minimal/main_test.v` |
| [multi-window](multi-window/) | Multi-window creation (`Main`, `Inspector`), `window.Window` state, `emit_all`, refcounted teardown | `multi-window/main_test.v` |
| [markdown-editor](markdown-editor/) | Split-pane Markdown editor with XSS-safe converter and capability-gated `markdown.render` IPC | `markdown-editor/{markdown,main}_test.v` |
| [ipc-echo](ipc-echo/) | Real `vulpi.ipc.Router`, `ipc.CommandSpec` TS bindings, and deny-by-default `capabilities.PermissionSet` | `ipc-echo/main_test.v` |
| [plugin-bridge](plugin-bridge/) | Real `vulpi.plugins.adapters` (`fs`, `storage`, `osinfo`, `i18n`, `http`, `log`, `process_info`) | `plugin-bridge/main_test.v` |
| [notes](notes/) | Persistent notes app backed by `vulpi.plugins.storage` + embedded `index.html` + restart tests | `notes/main_test.v` |
| [desktop-notes-studio](desktop-notes-studio/) | Workspace notes: `vulpi.config.json`, `ipc.Channel` streaming, `vulpi://ipc-bin/`, plugins, menus, tray & folder dialog | `desktop-notes-studio/main_test.v` |
| [multimedia-studio](multimedia-studio/) | Reference App A: `asset://` HTTP `206 Range` media streaming, `GrantRegistry`, `fs.export_file`, window/monitors | `multimedia-studio/main_test.v` |
| [ai-app-playground](ai-app-playground/) | Reference App B: `sandboxapp://` custom scheme + `503 -> 200` `SchemeGate`, isolated roots, `ContentRuleList`, confinement | `ai-app-playground/main_test.v` |
| [streaming-workbench](streaming-workbench/) | Reference App C: `http.stream` SSE over `ipc.Channel`, `http.cancel`, atomic `0600` `http.download`, `vulpi://ipc-bin/`, `opener`/`idle` | `streaming-workbench/main_test.v` |
| [mobile-probe](mobile-probe/) | Cross-platform Android, iOS Simulator, iOS device, and desktop `WebviewBackend` bridge probe (`os.info`/`power.info`/`connectivity.info`/`permissions.check`/`window.set_status_bar` granted, `fs.read` denied) + safe-area CSS & deep links | `mobile-probe/main_test.v` |
| [mobile-showcase](mobile-showcase/) | Reference Mobile Showcase (`v0.19.0+`): P0/P1 mobile plugins (`haptics`, `share`, `biometrics`, `geolocation`, `keyboard`, `camera`), `webview.capture_snapshot`, OS runtime permissions, status bar, safe-area CSS, `asset://` HTTP `206 Range`, `BinaryStore`, and deep-link / back events | `mobile-showcase/main_test.v` |

## Quickstart (`npm` / `npx` — Recommended)

Install the official Vulpi CLI via npm (or invoke it directly with `npx`) — no
global `vulpi` install required:

```bash
npm install --save-dev @vulpi-apps/cli
npx @vulpi-apps/cli doctor
```

- `npx vulpi doctor` and `npx vulpi check` run out of the box without V
  installed. `doctor` checks whether **V `0.5.3+`** and your OS WebView headers
  (**Linux WebKitGTK 4.1**, **macOS WKWebView**, or **Windows WebView2**) are
  ready for native builds.
- For manifest-backed reference apps (`desktop-notes-studio`,
  `multimedia-studio`, `ai-app-playground`, `streaming-workbench`), run from the
  example directory once V + WebView headers are ready:

```bash
cd multimedia-studio
npx vulpi check
npx vulpi dev
npx vulpi build --profile release
```

For mobile targets (`v0.19.0+`, demonstrated in [mobile-probe](mobile-probe/)
and [mobile-showcase](mobile-showcase/)):

```bash
npx @vulpi-apps/cli doctor --target android
npx @vulpi-apps/cli build --target android
npx @vulpi-apps/cli build --target ios-sim   # macOS with Xcode
npx @vulpi-apps/cli dev --target android     # LAN HTTP server + terminal QR code
```

## Alternative channels (Homebrew / AUR / V-native)

- **Homebrew:** `brew tap vulpi-apps/tap && brew install vulpi`
- **Arch Linux AUR:** `yay -S vulpi-bin` (prebuilt) or `yay -S vulpi` (source)
- **V-native module setup:** Install Vulpi or link a local `vulpi` checkout into `~/.vmodules`:

```bash
./plugin-bridge/setup.sh
```

CI checks out `vulpi-apps/vulpi` and verifies formatting, headless tests,
native compilation (Linux, macOS, Windows), `v run` no-display exit,
Xvfb `--smoke` runs across all twelve examples, and mobile C-codegen
(`-os android`, `-os ios`) + Android APK verification on `mobile-probe`.

## Run and test directly with `v`

Check `pgrep -a -x v` first, run from `~/.vmodules`, and serialize local V
commands with `flock` and a 2 GiB memory scope:

```bash
pgrep -a -x v && exit 1
cd ~/.vmodules && \
  flock /tmp/vlang_science_v.lock \
  systemd-run --user --scope --quiet -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% \
  /usr/bin/env VJOBS=1 v -no-parallel -cc gcc test /path/to/examples/multimedia-studio/
```

## License

MIT.
