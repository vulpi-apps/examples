// Example multi-window demonstrates multi-window creation, tracking,
// and refcounted native teardown using `vulpi.runtime` and `vulpi.window`.
//
// `main.v` opens two real native webview windows (`Main` and `Inspector`)
// via `runtime.WebviewBackend`, while `main_test.v` exercises the same
// `runtime.Backend` contract headlessly via `runtime.MockBackend`.
module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.runtime

const multi_window_name = 'main'
const multi_window_origin = 'vulpi://app'
const command_window_status = 'window.status'

const multi_window_html = '<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Vulpi Multi-Window</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 2rem; background: #0f172a; color: #e2e8f0; }
  section { max-width: 34rem; padding: 1.5rem; border-radius: 12px; background: #1e293b; border: 1px solid #334155; }
  button { padding: 0.5rem 1rem; border-radius: 8px; border: none; background: #38bdf8; color: #0f172a; font-weight: 600; cursor: pointer; }
  pre { background: #0f172a; padding: 0.75rem; border-radius: 8px; }
</style>
</head>
<body>
<section>
  <h1>Vulpi Multi-Window</h1>
  <p>Two native windows managed with refcounted event-loop teardown.</p>
  <button id="status-btn" type="button">Query Status</button>
  <pre id="status">Ready</pre>
</section>
<script>
const statusEl = document.getElementById("status");
document.getElementById("status-btn").addEventListener("click", async () => {
  try {
    statusEl.textContent = await window.__vulpi__.invoke("window.status", "");
  } catch (err) {
    statusEl.textContent = "Error: " + err.message;
  }
});
if (window.__vulpi__ && typeof window.__vulpi__.listen === "function") {
  window.__vulpi__.listen("windows:ready", (payload) => {
    statusEl.textContent = "Event windows:ready -> " + JSON.stringify(payload);
  });
}
</script>
</body>
</html>'

// create_window_pair creates the primary `Main` window and a secondary
// `Inspector` window through `backend`. When `close_after` is true it
// destroys them in reverse creation order (`Inspector`, then `Main`).
pub fn create_window_pair(mut backend runtime.Backend, close_after bool) ![]int {
	mut main_id := 0
	mut inspector_id := 0
	if mut backend is runtime.WebviewBackend {
		main_id = backend.create_window_with(runtime.WindowCreateOptions{
			label:  multi_window_name
			title:  'Main'
			width:  800
			height: 600
		})!
		inspector_id = backend.create_window_with(runtime.WindowCreateOptions{
			label:  'inspector'
			title:  'Inspector'
			width:  400
			height: 600
		})!
	} else {
		main_id = backend.create_window('Main', 800, 600)!
		inspector_id = backend.create_window('Inspector', 400, 600)!
	}
	if close_after {
		backend.destroy_window(inspector_id)!
		backend.destroy_window(main_id)!
	}
	return [main_id, inspector_id]
}

// build_app constructs the primary runtime app and wires `window.status`.
pub fn build_app(backend runtime.Backend) !runtime.App {
	mut app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Multi-Window'
		title:  'Main'
		width:  800
		height: 600
	}, backend)!
	app.register_command_handler(command_window_status, fn (_arg string) !string {
		return '{"windows":2}'
	})!
	mut b := backend
	if mut b is runtime.WebviewBackend {
		mut wb_ref := b
		wb_ref.grant_capability(capabilities.Capability{
			window:  multi_window_name
			command: command_window_status
			scopes:  [multi_window_origin]
		})
		wb_ref.register_command(command_window_status, fn [mut wb_ref] (_msg ipc.Message) !string {
			return '{"open_windows":${wb_ref.open_count()}}'
		})
	}
	return app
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
		window_name:                multi_window_name
		url:                        '${multi_window_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		assets:                     {
			'index.html': multi_window_html.bytes()
		}
	}) or {
		fail_exit(err)
		return
	}
	_ := build_app(wb) or {
		fail_exit(err)
		return
	}
	mut b := runtime.Backend(wb)
	if is_smoke {
		ids := create_window_pair(mut b, false) or {
			fail_exit(err)
			return
		}
		open_before := wb.open_count()
		wb.set_title(ids[1], 'Inspector (Smoke)') or {
			fail_exit(err)
			return
		}
		state := wb.window_state(ids[1]) or {
			fail_exit(err)
			return
		}
		wb.emit_all('windows:ready', '{"count":${open_before}}') or {
			fail_exit(err)
			return
		}
		wb.destroy_window(ids[1]) or {
			fail_exit(err)
			return
		}
		wb.destroy_window(ids[0]) or {
			fail_exit(err)
			return
		}
		println('multi-window: smoke ok ids=${ids} title="${state.config.title}" open_before=${open_before} open_after=${wb.open_count()}')
		return
	}
	ids := create_window_pair(mut b, false) or {
		fail_exit(err)
		return
	}
	wb.set_title(ids[1], 'Inspector (Live)') or {
		fail_exit(err)
		return
	}
	wb.emit_all('windows:ready', '{"count":${wb.open_count()}}') or {
		fail_exit(err)
		return
	}
	wb.run() or { fail_exit(err) }
}
