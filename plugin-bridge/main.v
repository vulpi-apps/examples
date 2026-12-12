// plugin-bridge shows the real Vulpi v0.14.0 plugin adapters end to end
// through the canonical `build_app(backend runtime.Backend, root string)`
// seam:
// - `main.v` opens a `runtime.WebviewBackend` serving `vulpi://app/index.html`
//   (or runs `--headless` / `--smoke` for CLI & CI verification)
// - `main_test.v` tests the real adapters, `ipc.Router`,
//   `capabilities.PermissionSet`, and `runtime.MockBackend` headlessly.
module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.plugins.fs
import vulpi.plugins.http
import vulpi.plugins.log
import vulpi.runtime

const bridge_window = 'main'
const bridge_origin = 'vulpi://app'

const bridge_html = '<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Vulpi Plugin Bridge</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 2rem; background: #0f172a; color: #e2e8f0; }
  main { max-width: 44rem; padding: 1.5rem; border-radius: 12px; background: #1e293b; border: 1px solid #334155; }
  .actions { display: flex; flex-wrap: wrap; gap: 0.5rem; margin-bottom: 1rem; }
  button { padding: 0.5rem 0.9rem; border-radius: 8px; border: none; background: #f97316; color: #0f172a; font-weight: 600; cursor: pointer; }
  button.secondary { background: #334155; color: #e2e8f0; }
  pre { background: #0f172a; padding: 0.9rem; border-radius: 8px; overflow-x: auto; }
</style>
</head>
<body>
<main>
  <h1>Vulpi Plugin Bridge (v0.14.0)</h1>
  <p>Dispatches real <code>vulpi.plugins.adapters</code> commands over <code>vulpi://app</code>.</p>
  <div class="actions">
    <button id="btn-os" type="button">os.info</button>
    <button id="btn-proc" type="button">process.info</button>
    <button id="btn-locale" type="button">i18n.locale</button>
    <button id="btn-storage" type="button">storage round-trip</button>
    <button id="btn-deny" class="secondary" type="button">Test Denied fs.list</button>
  </div>
  <pre id="out">Ready</pre>
</main>
<script>
const out = document.getElementById("out");
async function run(fn) {
  try {
    out.textContent = await fn();
  } catch (err) {
    out.textContent = "Denied / Error: " + err.message;
  }
}
document.getElementById("btn-os").addEventListener("click", () => run(() => window.__vulpi__.invoke("os.info", "")));
document.getElementById("btn-proc").addEventListener("click", () => run(() => window.__vulpi__.invoke("process.info", "")));
document.getElementById("btn-locale").addEventListener("click", () => run(() => window.__vulpi__.invoke("i18n.locale", "")));
document.getElementById("btn-storage").addEventListener("click", () => run(async () => {
  await window.__vulpi__.invoke("storage.set", "theme\\ndark");
  return "theme=" + await window.__vulpi__.invoke("storage.get", "theme");
}));
document.getElementById("btn-deny").addEventListener("click", () => run(() => window.__vulpi__.invoke("fs.list", "")));
</script>
</body>
</html>'

// granted_commands lists the plugin commands explicitly granted to this app.
pub fn granted_commands() []string {
	return [
		adapters.command_fs_read,
		adapters.command_fs_write,
		adapters.command_storage_set,
		adapters.command_storage_get,
		adapters.command_os_info,
		adapters.command_i18n_locale,
		adapters.command_log_write,
		adapters.command_http_get,
		adapters.command_process_info,
	]
}

// granted_perms returns permissions for the adapters this example uses,
// scoped to the `main` window and `vulpi://app` origin. Everything else
// stays denied by default.
pub fn granted_perms() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for command in granted_commands() {
		perms.grant(capabilities.Capability{
			window:  bridge_window
			command: command
			scopes:  [bridge_origin]
		})
	}
	return perms
}

// fake_fetch stands in for the network so the example runs offline. A
// real app injects its own fetcher or uses the default HTTPS one.
fn fake_fetch(url string) !string {
	return 'offline-body-for:${url}'
}

// build_router wires the adapters onto a router rooted at `root`.
pub fn build_router(root string) !(ipc.Router, &log.Logger) {
	scoped := fs.new_scoped_fs(root)!
	mut logger := log.new_logger(.info)
	client := http.HttpClient{
		allowed_hosts: ['example.com']
		fetch:         fake_fetch
	}
	mut router := ipc.new_router()
	adapters.new_adapters_with_http(scoped, client, mut logger, granted_perms(), bridge_window,
		bridge_origin).register(mut router)
	return router, &logger
}

// build_app constructs the plugin-bridge `runtime.App` over `backend`,
// wiring all granted commands onto both `app` and `WebviewBackend`.
pub fn build_app(backend runtime.Backend, root string) !(runtime.App, ipc.Router, &log.Logger) {
	router, logger := build_router(root)!
	mut app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Plugin Bridge'
		title:  'Vulpi Plugin Bridge'
		width:  900
		height: 620
	}, backend)!
	for cmd in granted_commands() {
		c := cmd
		app.register_command_handler(c, fn [router, c] (arg string) !string {
			return router.dispatch(ipc.new_message('app', c, arg))
		})!
	}
	mut b := backend
	if mut b is runtime.WebviewBackend {
		for cmd in granted_commands() {
			c := cmd
			b.grant_capability(capabilities.Capability{
				window:  bridge_window
				command: c
				scopes:  [bridge_origin]
			})
			b.register_command(c, fn [router] (msg ipc.Message) !string {
				return router.dispatch(msg)
			})
		}
		b.register_command(adapters.command_fs_list, fn [router] (msg ipc.Message) !string {
			return router.dispatch(msg)
		})
	}
	return app, router, logger
}

fn run_demo_steps(router ipc.Router) {
	steps := [
		[adapters.command_fs_write, 'notes/hello.txt\nhello from the bridge'],
		[adapters.command_fs_read, 'notes/hello.txt'],
		[adapters.command_storage_set, 'theme\ndark'],
		[adapters.command_storage_get, 'theme'],
		[adapters.command_os_info, ''],
		[adapters.command_i18n_locale, ''],
		[adapters.command_process_info, ''],
		[adapters.command_http_get, 'https://example.com/'],
		[adapters.command_log_write, 'info:example finished'],
	]
	for i, step in steps {
		result := router.dispatch(ipc.new_message('${i + 1}', step[0], step[1])) or {
			println('${step[0]} -> error: ${err}')
			continue
		}
		println('${step[0]} -> ${result}')
	}
	router.dispatch(ipc.new_message('deny-check', adapters.command_fs_list, '')) or {
		println('${adapters.command_fs_list} -> denied as expected: ${err}')
		return
	}
	println('ERROR: fs.list should have been denied')
}

// fail_exit prints a structured error message and exits with a non-zero status.
fn fail_exit(err IError) {
	eprintln(err.msg())
	code := err.code()
	exit(if code > 0 { code } else { 1 })
}

fn main() {
	root := os.join_path(os.temp_dir(), 'vulpi-plugin-bridge-example')
	os.mkdir_all(root) or {
		fail_exit(err)
		return
	}
	if '--headless' in os.args {
		router, _ := build_router(root) or {
			fail_exit(err)
			return
		}
		run_demo_steps(router)
		return
	}
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                bridge_window
		url:                        '${bridge_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		assets:                     {
			'index.html': bridge_html.bytes()
		}
	}) or {
		fail_exit(err)
		return
	}
	mut app, router, _ := build_app(wb, root) or {
		fail_exit(err)
		return
	}
	app.run() or {
		fail_exit(err)
		return
	}
	if is_smoke {
		run_demo_steps(router)
		app.shutdown() or {
			fail_exit(err)
			return
		}
		println('plugin-bridge: smoke ok state=${app.state}')
		return
	}
	wb.run() or { fail_exit(err) }
}
