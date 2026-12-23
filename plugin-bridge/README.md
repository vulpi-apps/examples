# plugin-bridge

Demonstrates the real `vulpi.plugins.adapters` commands (`fs`, `storage`,
`osinfo`, `i18n`, `http`, `log`, `process_info`) wired onto a real
`vulpi.ipc.Router`, gated by a deny-by-default `vulpi.capabilities`
`PermissionSet`, and hosted by `runtime.WebviewBackend` at
`vulpi://app/index.html`.

## Quickstart (`npm` / `npx`)

```bash
# Works out of the box without V installed; verifies V 0.5.3+ & OS WebView headers:
npx @vulpi-apps/cli doctor
```

> Tip: Install locally with `npm install --save-dev @vulpi-apps/cli` to run
> `npx vulpi ...` (or use Homebrew / AUR).

## V-native setup

Link the `vulpi` checkout root into `~/.vmodules` once:

```bash
v run setup.vsh       # or: v run setup.vsh /path/to/vulpi-apps/vulpi
```

CI dynamically resolves and checks out the latest `vulpi-apps/vulpi` release tag.

## Run and test (V CLI)

```bash
v test plugin-bridge/
v run plugin-bridge/                   # launches Plugin Bridge webview
v run plugin-bridge/ -- --headless     # CLI router dispatch only
xvfb-run -a v run plugin-bridge/ -- --smoke
```
