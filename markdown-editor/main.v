// Example markdown-editor is a Vulpi v0.14.0 desktop markdown previewer.
//
// `markdown.v` provides the pure XSS-safe converter; `main.v` wires it
// onto `runtime.WebviewBackend` with a split-pane editor UI served at
// `vulpi://app/index.html` and gated by `vulpi.capabilities`.
module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.runtime

const md_window = 'main'
const md_origin = 'vulpi://app'
const command_markdown_render = 'markdown.render'

const editor_html = '<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Vulpi Markdown Editor</title>
<style>
  * { box-sizing: border-box; }
  body { margin: 0; font-family: system-ui, sans-serif; background: #0f172a; color: #e2e8f0; display: grid; grid-template-rows: auto 1fr; height: 100vh; }
  header { padding: 0.75rem 1.25rem; border-bottom: 1px solid #334155; display: flex; justify-content: space-between; align-items: center; }
  main { display: grid; grid-template-columns: 1fr 1fr; gap: 1px; background: #334155; min-height: 0; }
  textarea { width: 100%; height: 100%; border: none; padding: 1rem; background: #0f172a; color: #f8fafc; font-family: ui-monospace, monospace; font-size: 14px; resize: none; }
  #preview { padding: 1rem 1.25rem; background: #111827; overflow: auto; }
  #preview a { color: #38bdf8; }
  #preview code { background: #1e293b; padding: 0.15rem 0.35rem; border-radius: 4px; }
</style>
</head>
<body>
<header>
  <strong>Vulpi Markdown Editor</strong>
  <span id="status">XSS-safe native render via markdown.render</span>
</header>
<main>
  <textarea id="source"># Vulpi Markdown

Write **bold**, `code`, and [links](https://vulpi-apps.github.io/).

&lt;script&gt;alert(1)&lt;/script&gt;</textarea>
  <article id="preview"></article>
</main>
<script>
const sourceEl = document.getElementById("source");
const previewEl = document.getElementById("preview");
const statusEl = document.getElementById("status");
async function renderNow() {
  try {
    const html = await window.__vulpi__.invoke("markdown.render", sourceEl.value);
    previewEl.innerHTML = html;
    statusEl.textContent = "Rendered " + sourceEl.value.length + " bytes";
  } catch (err) {
    statusEl.textContent = "Error: " + err.message;
  }
}
sourceEl.addEventListener("input", renderNow);
window.addEventListener("load", renderNow);
</script>
</body>
</html>'

// markdown_permissions returns the deny-by-default capability set for the editor.
pub fn markdown_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	perms.grant(capabilities.Capability{
		window:  md_window
		command: command_markdown_render
		scopes:  [md_origin]
	})
	return perms
}

// render_checked renders `source` only if `perms` permits `markdown.render`.
pub fn render_checked(perms capabilities.PermissionSet, source string) !string {
	if !perms.check(command_markdown_render, md_window, md_origin) {
		return error('capabilities: command "${command_markdown_render}" denied')
	}
	return markdown_to_html(source)
}

// build_app constructs the markdown editor runtime app over `backend`.
pub fn build_app(backend runtime.Backend) !(runtime.App, capabilities.PermissionSet) {
	mut app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Markdown Editor'
		title:  'Vulpi Markdown Editor'
		width:  1024
		height: 700
	}, backend)!
	perms := markdown_permissions()
	app.register_command_handler(command_markdown_render, fn [perms] (arg string) !string {
		return render_checked(perms, arg)
	})!
	mut b := backend
	if mut b is runtime.WebviewBackend {
		b.grant_capability(capabilities.Capability{
			window:  md_window
			command: command_markdown_render
			scopes:  [md_origin]
		})
		b.register_command(command_markdown_render, fn [perms] (msg ipc.Message) !string {
			return render_checked(perms, msg.payload)
		})
	}
	return app, perms
}

// fail_exit prints a structured error message and exits with a non-zero status.
fn fail_exit(err IError) {
	eprintln(err.msg())
	code := err.code()
	exit(if code > 0 { code } else { 1 })
}

fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                md_window
		url:                        '${md_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		assets:                     {
			'index.html': editor_html.bytes()
		}
	}) or {
		fail_exit(err)
		return
	}
	mut app, _ := build_app(wb) or {
		fail_exit(err)
		return
	}
	app.run() or {
		fail_exit(err)
		return
	}
	if is_smoke {
		sample := '# Title\n\nHello **world**, read `code` and [V](https://vlang.io).\n\n<script>alert(1)</script>'
		rendered := app.dispatch_command(command_markdown_render, sample) or {
			fail_exit(err)
			return
		}
		app.shutdown() or {
			fail_exit(err)
			return
		}
		println('markdown-editor: smoke ok bytes=${rendered.len} state=${app.state}')
		return
	}
	wb.run() or { fail_exit(err) }
}
