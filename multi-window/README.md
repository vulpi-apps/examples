# Multi-window example

Creates two windows (`Main`, `Inspector`) through a local `MockBackend`
that mirrors `vulpi.runtime.MockBackend`: sequential window ids,
title/size validation, fail-closed destroy of unknown ids. Windows are
destroyed in reverse creation order. No native window is opened.

Maturity: implemented and unit tested headless (`main_test.v` via
`v test multi-window/`); not integration tested with a real backend.

## Run

```bash
v run multi-window/
```

Expected: two `[mock] window.create` lines, two destroys, and a summary.
