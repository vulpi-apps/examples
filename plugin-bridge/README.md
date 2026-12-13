# plugin-bridge

Demonstrates the real `vulpi.plugins.adapters` commands (`fs`, `storage`,
`osinfo`, `i18n`, `http`, `log`, `process_info`) wired onto a real
`vulpi.ipc.Router`, gated by a deny-by-default `vulpi.capabilities`
`PermissionSet`, and hosted by `runtime.WebviewBackend` at
`vulpi://app/index.html`.

## Setup

Link the `vulpi` checkout root into `~/.vmodules` once:

```bash
./setup.sh            # or: ./setup.sh /path/to/vulpi-apps/vulpi
```

CI dynamically resolves and checks out the latest `vulpi-apps/vulpi` release tag.

## Run and test

```bash
v test plugin-bridge/
v run plugin-bridge/                   # launches Plugin Bridge webview
v run plugin-bridge/ -- --headless     # CLI router dispatch only
xvfb-run -a v run plugin-bridge/ -- --smoke
```
