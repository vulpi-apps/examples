# Minimal example

The smallest Vulpi application example, copied from the pattern in
`vulpi/examples/minimal`. It runs the intended runtime lifecycle (init,
window, webview, load, show, run, teardown) against a local `MockBackend`
that prints each step, so it runs headless with no display or webview.

Maturity: implemented and unit tested headless; not a real Vulpi app —
it does not import `vulpi.runtime` and opens no window.

## Run

```bash
v test examples/minimal/   # from this repo root: v test minimal/
v run minimal/
```

Expected output starts with `[mock] runtime.init` and ends with
`[mock] runtime.shutdown`, then a completion summary line.
