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

## Run and test

```bash
v test multimedia-studio/
v run multimedia-studio/
xvfb-run -a v run multimedia-studio/ -- --smoke
```
