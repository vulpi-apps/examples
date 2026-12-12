# Minimal example

The smallest Vulpi v0.14.0 desktop application using the canonical
`build_app(backend runtime.Backend)` seam:

- `main.v` creates a real `runtime.WebviewBackend` serving
  `vulpi://app/index.html` and enters the native event loop (`wb.run()`).
- `main_test.v` runs headlessly against `runtime.MockBackend` and also
  verifies `vulpi://app/index.html` asset resolution and capability checks.

## Run and test

```bash
v test minimal/
v run minimal/                # launches native webview window (requires display)
xvfb-run -a v run minimal/ -- --smoke   # headless X11 smoke check
```
