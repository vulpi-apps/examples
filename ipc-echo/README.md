# IPC echo example

Demonstrates real `vulpi.ipc.Router`, `vulpi.ipc.CommandSpec`, and
deny-by-default `vulpi.capabilities.PermissionSet` over `vulpi.runtime`:

- `main.v` wires `echo` onto `runtime.WebviewBackend` (serving an
  interactive tester at `vulpi://app/index.html`) using real `vulpi.ipc`
  and `vulpi.capabilities`.
- `main_test.v` tests granted dispatch, deny-by-default, deny overrides
  allow, unknown-command fail-closed, TypeScript binding export, and
  `runtime.MockBackend` lifecycle.

## Run and test

```bash
v test ipc-echo/
v run ipc-echo/                # launches IPC Echo webview window
xvfb-run -a v run ipc-echo/ -- --smoke
```
