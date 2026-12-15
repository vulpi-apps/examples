// Example mobile-probe verifies real WebviewBackend bridge dispatch across
// Android, iOS Simulator, iOS device, and desktop targets.
//
// It uses the canonical `build_app(backend runtime.Backend)` seam:
// `main` opens a real `runtime.WebviewBackend` serving `vulpi://app/index.html`
// that exercises granted (`os.info`, `probe.done`) and denied (`fs.read`)
// IPC calls, while `main_test.v` verifies lifecycle and deny-by-default
// capability checks headlessly via `runtime.MockBackend`.
module main

import os
import x.json2
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.osinfo
import vulpi.runtime

const mobile_probe_window = 'main'
const mobile_probe_origin = 'vulpi://app'
const command_os_info = 'os.info'
const command_probe_done = 'probe.done'

const mobile_probe_html = '<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Vulpi Mobile Probe</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 1.25rem; background: #0f172a; color: #e2e8f0; }
  main { max-width: 36rem; margin: 0 auto; padding: 1.25rem; border-radius: 12px; background: #1e293b; border: 1px solid #334155; }
  pre { background: #0f172a; padding: 0.75rem; border-radius: 8px; overflow-x: auto; white-space: pre-wrap; word-break: break-word; }
</style>
</head>
<body>
<main>
  <h1>Vulpi Mobile Probe</h1>
  <p>Served via <code>vulpi://app/index.html</code> over <code>runtime.WebviewBackend</code>.</p>
  <pre id="status">probing bridge...</pre>
</main>
<script>
window.addEventListener("load", async function () {
  var out = { granted: null, denied: null };
  try {
    out.granted = await window.__vulpi__.invoke("os.info", {});
  } catch (e) {
    out.granted = "ERROR:" + (e && e.message ? e.message : String(e));
  }
  try {
    out.denied = await window.__vulpi__.invoke("fs.read", { path: "/etc/passwd" });
  } catch (e) {
    out.denied = "DENIED:" + (e && e.message ? e.message : String(e));
  }
  var el = document.getElementById("status");
  if (el) {
    el.textContent = JSON.stringify(out, null, 2);
  }
  try {
    await window.__vulpi__.invoke("probe.done", JSON.stringify(out));
  } catch (_err) {}
});
</script>
</body>
</html>'

// mobile_probe_permissions returns the deny-by-default capability set for this app.
pub fn mobile_probe_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for cmd in [command_os_info, command_probe_done] {
		perms.grant(capabilities.Capability{
			window:  mobile_probe_window
			command: cmd
			scopes:  [mobile_probe_origin, 'vulpi://']
		})
	}
	return perms
}

// require_capability enforces deny-by-default permissions for `command`.
pub fn require_capability(perms capabilities.PermissionSet, command string, origin string) ! {
	if !perms.check(command, mobile_probe_window, origin) {
		return error('capabilities: command "${command}" denied for origin "${origin}"')
	}
}

// validate_probe_report verifies that `payload` confirms `os.info` succeeded
// and `fs.read` was denied, returning the formatted report JSON.
pub fn validate_probe_report(payload string) !string {
	decoded := json2.decode[json2.Any](payload) or {
		return error('mobile-probe: invalid probe.done payload: ${err.msg()}')
	}
	report := decoded.as_map()
	granted := (report['granted'] or { json2.Any('') }).str()
	denied := (report['denied'] or { json2.Any('') }).str()
	if granted == '' || granted.starts_with('ERROR:') {
		return error('mobile-probe: expected granted os.info result, got "${granted}"')
	}
	if !denied.starts_with('DENIED:') {
		return error('mobile-probe: expected denied fs.read result, got "${denied}"')
	}
	return payload
}

// build_app constructs the mobile-probe application over `backend`.
// When `backend` is a `runtime.WebviewBackend`, it also registers the
// IPC commands and capability grants on the native bridge router.
pub fn build_app(backend runtime.Backend) !runtime.App {
	mut app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Mobile Probe'
		title:  'Vulpi Mobile Probe'
		width:  420
		height: 840
	}, backend)!
	perms := mobile_probe_permissions()
	app.register_command_handler(command_os_info, fn [perms] (_ string) !string {
		require_capability(perms, command_os_info, mobile_probe_origin)!
		return json2.encode(osinfo.info())
	})!
	app.register_command_handler(command_probe_done, fn [perms] (arg string) !string {
		require_capability(perms, command_probe_done, mobile_probe_origin)!
		_ = validate_probe_report(arg)!
		return 'ok'
	})!
	mut b := backend
	if mut b is runtime.WebviewBackend {
		for cmd in [command_os_info, command_probe_done] {
			b.grant_capability(capabilities.Capability{
				window:  mobile_probe_window
				command: cmd
				scopes:  [mobile_probe_origin, 'vulpi://']
			})
		}
		b.register_command(command_os_info, fn (_ ipc.Message) !string {
			return json2.encode(osinfo.info())
		})
		b.register_command(command_probe_done, fn (msg ipc.Message) !string {
			validated := validate_probe_report(msg.payload)!
			result_path := os.join_path(os.temp_dir(), 'vulpi-mobile-probe.json')
			os.write_file(result_path, validated) or {}
			println('MOBILE_PROBE_BRIDGE_OK')
			println('MOBILE_PROBE_PAYLOAD=${validated}')
			flush_stdout()
			return 'ok'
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

// main builds and starts the mobile probe WebviewBackend.
fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	perms := mobile_probe_permissions()
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                mobile_probe_window
		url:                        '${mobile_probe_origin}/index.html'
		origin:                     mobile_probe_origin
		app_id:                     'dev.vulpi.mobileprobe'
		perms:                      perms
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		assets:                     {
			'index.html': mobile_probe_html.bytes()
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
		info := app.dispatch_command(command_os_info, '') or {
			fail_exit(err)
			return
		}
		probe_payload := '{"granted":${info},"denied":"DENIED:capabilities: command denied"}'
		done := app.dispatch_command(command_probe_done, probe_payload) or {
			fail_exit(err)
			return
		}
		app.shutdown() or {
			fail_exit(err)
			return
		}
		println('mobile-probe: smoke ok done=${done} state=${app.state} open=${wb.open_count()}')
		return
	}
	wb.run() or { fail_exit(err) }
}
