# Minimal example

The smallest Vulpi desktop application using the canonical
`build_app(backend runtime.Backend)` seam:

- `main.v` creates a real `runtime.WebviewBackend` serving
  `vulpi://app/index.html` and enters the native event loop (`wb.run()`).
- `main_test.v` runs headlessly against `runtime.MockBackend` and also
  verifies `vulpi://app/index.html` asset resolution and capability checks.

## Check environment (`npm` / `npx`)

```bash
# Works out of the box without V installed; verifies V 0.5.3+ & OS WebView headers:
npx @vulpi-apps/cli doctor
```

> Tip: Install locally with `npm install --save-dev @vulpi-apps/cli` to run
> `npx vulpi ...` (or use Homebrew / AUR).

## Run and test (V CLI)

```bash
v test minimal/
v run minimal/                # launches native webview window (requires display)
xvfb-run -a v run minimal/ -- --smoke   # headless X11 smoke check
```
