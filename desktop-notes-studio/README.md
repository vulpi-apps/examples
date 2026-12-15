# Desktop Notes Studio (Flagship Reference App)

A multi-capability desktop workspace demonstrating Vulpi end to end:

- **Canonical runtime seam:** `build_app(backend runtime.Backend, cfg StudioConfig)`
  runs on `runtime.WebviewBackend` in `main.v` and `runtime.MockBackend` in `main_test.v`.
- **Custom protocol & manifest:** Serves embedded `ui/{index.html,styles.css,app.js}` at
  `vulpi://app/` with CSP and deny-by-default permissions from `vulpi.config.json`.
- **Typed IPC & streaming:** Defines `ipc.CommandSpec` descriptors (generating TypeScript
  bindings and JSON Schema), streams export progress over `ipc.Channel` (`channel:<id>:data` /
  `end` with credit backpressure), and stages exported Markdown bundles on `vulpi://ipc-bin/`.
- **Official non-reserved plugins:** `vulpi.plugins.fs` (`ScopedFs`), `vulpi.plugins.storage`
  (`Store`), `vulpi.plugins.osinfo`, `vulpi.plugins.process_info`, and `vulpi.plugins.log`
  (with automatic secret redaction).
- **Native desktop integration:** Application & context menus (`webview.MenuItem`), native
  folder dialog (`webview.pick_path`), and opt-in system tray (`webview.run_with_tray`).

## Quickstart (`npm` / `npx`)

```bash
# Check environment & manifest (works out of the box without V installed):
npx @vulpi-apps/cli doctor
npx @vulpi-apps/cli check

# Launch or build natively (requires V 0.5.3+ & OS WebView headers):
npx @vulpi-apps/cli dev
npx @vulpi-apps/cli build --profile release
```

> Tip: Install locally with `npm install --save-dev @vulpi-apps/cli` to run
> `npx vulpi ...` (or use Homebrew / AUR).

## Run and test (V CLI)

```bash
v test desktop-notes-studio/
v run desktop-notes-studio/                  # WebviewBackend desktop app
v run desktop-notes-studio/ -- --native-menu
v run desktop-notes-studio/ -- --tray
v run desktop-notes-studio/ -- --pick-folder
xvfb-run -a v run desktop-notes-studio/ -- --smoke
```
