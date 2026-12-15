# Markdown editor example

Desktop Markdown editor and XSS-safe subset converter powered by
`vulpi.runtime`, `vulpi.ipc`, and `vulpi.capabilities`:

- `markdown.v` implements the pure XSS-safe converter (HTML-escaping all
  raw input first and blocking `javascript:`, `data:`, and `vbscript:`
  links).
- `main.v` serves a split-pane live editor at `vulpi://app/index.html`
  over `runtime.WebviewBackend`, dispatching `markdown.render` through
  the native IPC bridge.
- `markdown_test.v` and `main_test.v` verify both the converter and the
  `runtime.MockBackend` + capability seam headlessly.

## Check environment (`npm` / `npx`)

```bash
# Works out of the box without V installed; verifies V 0.5.3+ & OS WebView headers:
npx @vulpi-apps/cli doctor
```

> Tip: Install locally with `npm install --save-dev @vulpi-apps/cli` to run
> `npx vulpi ...` (or use Homebrew / AUR).

## Run and test (V CLI)

```bash
v test markdown-editor/
v run markdown-editor/                # launches split-pane editor window
xvfb-run -a v run markdown-editor/ -- --smoke
```
