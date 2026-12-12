# Markdown editor example (converter only)

A pure markdown-to-HTML converter for a small subset — this is the
testable core a markdown editor would use. **There is no GUI editor.**

Supported: ATX headings `#`–`######`, paragraphs, `**bold**`, inline
`` `code` ``, fenced code blocks, and `[text](url)` links. Not supported:
lists, images, tables, emphasis with `_`/`*`, raw HTML passthrough.

Safety: all input is HTML-escaped before inline markup is generated, and
`javascript:`, `data:`, and `vbscript:` links are rendered as plain text,
so source markup cannot be injected into the output.

Maturity: implemented and unit tested (`markdown_test.v`); the subset is
deliberately small and is not a CommonMark implementation.

## Run

```bash
v run markdown-editor/
v test markdown-editor/
```
