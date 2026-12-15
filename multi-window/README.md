# Multi-window example

Creates two native windows (`Main` 800x600 and `Inspector` 400x600)
through the real `vulpi.runtime.Backend` interface:

- `main.v` uses `runtime.WebviewBackend` with refcounted multi-window
  lifecycle (`exit_on_last_window_closed: true`), window title updates,
  `window.Window` state inspection, and `emit_all` broadcasts.
- `main_test.v` exercises `create_window_pair`, `build_app`, and
  validation/failure paths headlessly against `runtime.MockBackend`.

## Check environment (`npm` / `npx`)

```bash
# Works out of the box without V installed; verifies V 0.5.3+ & OS WebView headers:
npx @vulpi-apps/cli doctor
```

> Tip: Install locally with `npm install --save-dev @vulpi-apps/cli` to run
> `npx vulpi ...` (or use Homebrew / AUR).

## Run and test (V CLI)

```bash
v test multi-window/
v run multi-window/                # opens Main and Inspector windows
xvfb-run -a v run multi-window/ -- --smoke
```
