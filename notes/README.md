# Notes example

Persistent desktop notes app backed by `vulpi.plugins.storage`,
`vulpi.plugins.osinfo`, `vulpi.capabilities`, and `vulpi.runtime`:

- `main.v` embeds `index.html` via `$embed_file('index.html')`, serves it
  through `runtime.WebviewBackend` at `vulpi://app/index.html`, and
  persists notes under `osinfo.standard_dirs().data_dir` (or
  `VULPI_NOTES_DATA_DIR`).
- `main_test.v` verifies cross-restart persistence, blank-note rejection,
  capability denials, and embedded asset resolution via
  `runtime.MockBackend`.

## Check environment (`npm` / `npx`)

```bash
# Works out of the box without V installed; verifies V 0.5.3+ & OS WebView headers:
npx @vulpi-apps/cli doctor
```

> Tip: Install locally with `npm install --save-dev @vulpi-apps/cli` to run
> `npx vulpi ...` (or use Homebrew / AUR).

## Run and test (V CLI)

```bash
v test notes/
v run notes/                   # launches persistent Notes webview window
xvfb-run -a v run notes/ -- --smoke
```
