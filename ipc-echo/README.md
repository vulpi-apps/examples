# IPC echo example

Dispatches an `echo` command through a local `Router` that mirrors
`vulpi.ipc.Router` (unknown and empty commands fail closed), gated by a
deny-by-default `PermissionSet` that mirrors `vulpi.capabilities`
(deny overrides allow). No webview or GUI is involved; the permission
model here is a command-name-only simplification of Vulpi's
window/command/origin capability check.

Maturity: implemented and unit tested headless (`main_test.v`), including
the capability deny test; not wired to a real webview bridge.

## Run

```bash
v run ipc-echo/   # prints echo:hello
v test ipc-echo/
```
