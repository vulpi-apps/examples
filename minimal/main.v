// Example minimal is the smallest Vulpi v0.14.0 desktop application.
//
// It uses the canonical `build_app(backend runtime.Backend)` seam:
// `main` passes a real `runtime.WebviewBackend` serving `vulpi://app/index.html`,
// while `main_test.v` exercises the same app logic headlessly via
// `runtime.MockBackend`.
module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.runtime

const minimal_window = 'main'
const minimal_origin = 'vulpi://app'
const command_app_ping = 'app.ping'

const minimal_html = '<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Vulpi Minimal</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 2rem; background: #0f172a; color: #e2e8f0; }
  main { max-width: 36rem; padding: 1.5rem; border-radius: 12px; background: #1e293b; border: 1px solid #334155; }
  button { padding: 0.5rem 1rem; border-radius: 8px; border: none; background: #f97316; color: #0f172a; font-weight: 600; cursor: pointer; }
  pre { background: #0f172a; padding: 0.75rem; border-radius: 8px; overflow-x: auto; }
</style>
</head>
<body>
<main>
  <h1>Hello from Vulpi v0.14.0</h1>
  <p>Served via <code>vulpi://app/index.html</code> over <code>runtime.WebviewBackend</code>.</p>
  <button id="ping-btn" type="button">Ping Native V</button>
  <pre id="output">Ready</pre>
</main>
<script>
const out = document.getElementById("output");
document.getElementById("ping-btn").addEventListener("click", async () => {
  try {
    const res = await window.__vulpi__.invoke("app.ping", "hello from webview");
    out.textContent = res;
  } catch (err) {
    out.textContent = "Error: " + err.message;
  }
});
if (window.__vulpi__ && typeof window.__vulpi__.listen === "function") {
  window.__vulpi__.listen("app:ready", (payload) => {
    out.textContent = "Event app:ready -> " + JSON.stringify(payload);
  });
}
</script>
</body>
</html>'

// minimal_permissions returns the deny-by-default capability set for this app.
pub fn minimal_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	perms.grant(capabilities.Capability{
		window:  minimal_window
		command: command_app_ping
		scopes:  [minimal_origin]
	})
	return perms
}

// build_app constructs the minimal application over `backend`.
// When `backend` is a `runtime.WebviewBackend`, it also registers the
// IPC command and capability grant on the native bridge router.
pub fn build_app(backend runtime.Backend) !runtime.App {
	mut app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Minimal'
		title:  'Vulpi Minimal'
		width:  800
		height: 600
	}, backend)!
	perms := minimal_permissions()
	app.register_command_handler(command_app_ping, fn [perms] (arg string) !string {
		if !perms.check(command_app_ping, minimal_window, minimal_origin) {
			return error('capabilities: command "${command_app_ping}" denied')
		}
		return 'pong:${arg}'
	})!
	mut b := backend
	if mut b is runtime.WebviewBackend {
		b.grant_capability(capabilities.Capability{
			window:  minimal_window
			command: command_app_ping
			scopes:  [minimal_origin]
		})
		b.register_command(command_app_ping, fn (msg ipc.Message) !string {
			return 'pong:${msg.payload}'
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

// main is the program entry point.
fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                minimal_window
		url:                        '${minimal_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		assets:                     {
			'index.html': minimal_html.bytes()
		}
	}) or {
		fail_exit(err)
		return
	}
	mut app := build_app(wb) or {
		fail_exit(err)
		return
	}
	app.run() or {
		fail_exit(err)
		return
	}
	if is_smoke {
		reply := app.dispatch_command(command_app_ping, 'smoke') or {
			fail_exit(err)
			return
		}
		app.emit('app:ready', '{"mode":"smoke"}') or {
			fail_exit(err)
			return
		}
		app.shutdown() or {
			fail_exit(err)
			return
		}
		println('minimal: smoke ok reply=${reply} state=${app.state} open=${wb.open_count()}')
		return
	}
	wb.run() or { fail_exit(err) }
}
