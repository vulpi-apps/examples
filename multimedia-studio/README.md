# Multimedia Studio (Reference App A)

Demonstrates Vulpi's filesystem-backed `asset://` protocol, multimedia
range streaming, dynamic capability grants, and native window integration:

- **`asset://` streaming & MIME coverage:** `webview.AssetRegistry` +
  `capabilities.GrantRegistry` serving deterministic offline `.wav`,
  `.svg`, and `.png` fixtures with HTTP `206 Partial Content` range
  seeking and `416` bounds handling.
- **Dynamic grants & atomic export:** `grant.list` / `grant.revoke` /
  `asset.revoke` immediately enforce `403 Forbidden` on revoked assets;
  `fs.export_file` atomically exports media with `0600` permissions.
- **Window & paths integration:** `window.*` state/monitor telemetry,
  `plugins.paths.PathResolver`, and native menu definitions.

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
v test multimedia-studio/
v run multimedia-studio/
xvfb-run -a v run multimedia-studio/ -- --smoke
```
