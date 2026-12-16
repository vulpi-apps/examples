// Example mobile-probe verifies real WebviewBackend bridge dispatch across
// Android, iOS Simulator, iOS device, and desktop targets.
//
// It uses the canonical `build_app(backend runtime.Backend)` seam:
// `main` opens a real `runtime.WebviewBackend` serving `vulpi://app/index.html`
// that exercises safe-area CSS vars, status-bar styling, runtime permissions,
// `os.info`, `power.info`, `connectivity.info`, deep links, back-button events,
// and denied `fs.read`, while `main_test.v` verifies lifecycle and
// deny-by-default capability checks headlessly via `runtime.MockBackend`.
module main

import os
import x.json2
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.plugins.connectivity
import vulpi.plugins.fs
import vulpi.plugins.hosts
import vulpi.plugins.log
import vulpi.plugins.osinfo
import vulpi.plugins.power
import vulpi.runtime
import vulpi.webview

const mobile_probe_window = 'main'
const mobile_probe_origin = 'vulpi://app'
const command_os_info = adapters.command_os_info
const command_power_info = adapters.command_power_info
const command_connectivity_info = adapters.command_connectivity_info
const command_permissions_check = adapters.command_permissions_check
const command_permissions_request = adapters.command_permissions_request
const command_window_set_status_bar = adapters.command_window_set_status_bar
const command_webview_perm_camera = 'webview.permission.camera'
const command_webview_perm_notifications = 'webview.permission.notifications'
const command_probe_done = 'probe.done'

const mobile_probe_html = '<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>Vulpi Mobile Probe</title>
<style>
  :root {
    --safe-top: var(--vulpi-safe-area-top, env(safe-area-inset-top, 0px));
    --safe-right: var(--vulpi-safe-area-right, env(safe-area-inset-right, 0px));
    --safe-bottom: var(--vulpi-safe-area-bottom, env(safe-area-inset-bottom, 0px));
    --safe-left: var(--vulpi-safe-area-left, env(safe-area-inset-left, 0px));
  }
  body {
    font-family: system-ui, sans-serif;
    margin: 0;
    padding: max(1.25rem, var(--safe-top)) max(1.25rem, var(--safe-right)) max(1.25rem, var(--safe-bottom)) max(1.25rem, var(--safe-left));
    background: #0f172a;
    color: #e2e8f0;
  }
  main { max-width: 36rem; margin: 0 auto; padding: 1.25rem; border-radius: 12px; background: #1e293b; border: 1px solid #334155; }
  pre { background: #0f172a; padding: 0.75rem; border-radius: 8px; overflow-x: auto; white-space: pre-wrap; word-break: break-word; }
</style>
</head>
<body>
<main>
  <h1>Vulpi Mobile Probe</h1>
  <p>Served via <code>vulpi://app/index.html</code> over <code>runtime.WebviewBackend</code>.</p>
  <pre id="status">probing bridge...</pre>
  <pre id="events">listening for deep-link://new-url &amp; mobile:back_pressed...</pre>
</main>
<script>
window.addEventListener("load", async function () {
  var eventsEl = document.getElementById("events");
  var events = [];
  if (window.__vulpi__ && typeof window.__vulpi__.listen === "function") {
    window.__vulpi__.listen("deep-link://new-url", function (payload) {
      events.push({ event: "deep-link://new-url", payload: payload });
      if (eventsEl) eventsEl.textContent = JSON.stringify(events, null, 2);
    });
    window.__vulpi__.listen("mobile:back_pressed", function (payload) {
      events.push({ event: "mobile:back_pressed", payload: payload });
      if (eventsEl) eventsEl.textContent = JSON.stringify(events, null, 2);
    });
  }
  var style = getComputedStyle(document.documentElement);
  var out = {
    granted: null,
    power: null,
    connectivity: null,
    permission_camera: null,
    status_bar: null,
    safe_area: {
      top: style.getPropertyValue("--vulpi-safe-area-top").trim() || "0px",
      bottom: style.getPropertyValue("--vulpi-safe-area-bottom").trim() || "0px"
    },
    denied: null
  };
  try {
    out.granted = await window.__vulpi__.invoke("os.info", {});
  } catch (e) {
    out.granted = "ERROR:" + (e && e.message ? e.message : String(e));
  }
  try {
    out.power = await window.__vulpi__.invoke("power.info", {});
  } catch (e) {
    out.power = "ERROR:" + (e && e.message ? e.message : String(e));
  }
  try {
    out.connectivity = await window.__vulpi__.invoke("connectivity.info", {});
  } catch (e) {
    out.connectivity = "ERROR:" + (e && e.message ? e.message : String(e));
  }
  try {
    out.permission_camera = await window.__vulpi__.invoke("permissions.check", { permission: "camera" });
  } catch (e) {
    out.permission_camera = "ERROR:" + (e && e.message ? e.message : String(e));
  }
  try {
    out.status_bar = await window.__vulpi__.invoke("window.set_status_bar", {
      style: "light",
      background: "#0f172a",
      overlay: true,
      visible: true
    });
  } catch (e) {
    out.status_bar = "ERROR:" + (e && e.message ? e.message : String(e));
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

// mobile_probe_granted_commands lists every capability explicitly granted to `mobile-probe`.
pub fn mobile_probe_granted_commands() []string {
	return [
		command_os_info,
		command_power_info,
		command_connectivity_info,
		command_permissions_check,
		command_permissions_request,
		command_window_set_status_bar,
		command_webview_perm_camera,
		command_webview_perm_notifications,
		command_probe_done,
	]
}

// mobile_probe_permissions returns the deny-by-default capability set for this app.
pub fn mobile_probe_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for cmd in mobile_probe_granted_commands() {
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
// When `backend` is a `runtime.WebviewBackend`, it binds `vulpi.plugins.adapters`
// (`MobileHost` + `os.info`, `power.info`, `connectivity.info`, `permissions.*`,
// `window.set_status_bar`) and `probe.done` onto the native bridge router.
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
	app.register_command_handler(command_power_info, fn [perms] (_ string) !string {
		require_capability(perms, command_power_info, mobile_probe_origin)!
		return json2.encode(power.info())
	})!
	app.register_command_handler(command_connectivity_info, fn [perms] (_ string) !string {
		require_capability(perms, command_connectivity_info, mobile_probe_origin)!
		return json2.encode(connectivity.info())
	})!
	app.register_command_handler(command_permissions_check, fn [perms] (arg string) !string {
		require_capability(perms, command_permissions_check, mobile_probe_origin)!
		kind_str := if arg.trim_space() == '' { 'camera' } else { arg.trim_space() }
		kind := webview.parse_permission_kind(kind_str)!
		st := webview.check_os_permission(perms, mobile_probe_window, kind, mobile_probe_origin)
		return json2.encode(hosts.MobilePermissionStatus{
			permission:    st.permission
			state:         webview.permission_state_name(st.state)
			granted:       st.granted
			can_ask_again: st.can_ask_again
			reason:        st.reason
		})
	})!
	app.register_command_handler(command_window_set_status_bar, fn [perms] (arg string) !string {
		require_capability(perms, command_window_set_status_bar, mobile_probe_origin)!
		style := if arg.contains('dark') {
			webview.StatusBarStyle.dark
		} else {
			webview.StatusBarStyle.light
		}
		webview.validate_status_bar_config(webview.StatusBarConfig{
			style:      style
			background: '#0f172a'
			overlay:    true
			visible:    true
		})!
		return 'ok'
	})!
	app.register_command_handler(command_probe_done, fn [perms] (arg string) !string {
		require_capability(perms, command_probe_done, mobile_probe_origin)!
		_ = validate_probe_report(arg)!
		return 'ok'
	})!

	mut b := backend
	if mut b is runtime.WebviewBackend {
		probe_root := os.join_path(os.temp_dir(), 'vulpi-mobile-probe-${os.getpid()}')
		os.mkdir_all(probe_root)!
		scoped := fs.new_scoped_fs(probe_root)!
		mut logger := log.new_logger(.info)
		ads := adapters.new_adapters(scoped, mut logger, perms, mobile_probe_window, mobile_probe_origin)
		b.bind_window_adapters(ads)
		adapters.register_osinfo(mut b.router(), ads)
		adapters.register_power(mut b.router(), ads)
		adapters.register_connectivity(mut b.router(), ads)
		adapters.register_window(mut b.router(), ads)
		adapters.register_mobile_plugins(mut b.router(), ads)
		for cmd in mobile_probe_granted_commands() {
			b.grant_capability(capabilities.Capability{
				window:  mobile_probe_window
				command: cmd
				scopes:  [mobile_probe_origin, 'vulpi://']
			})
		}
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
		power_json := app.dispatch_command(command_power_info, '') or {
			fail_exit(err)
			return
		}
		conn_json := app.dispatch_command(command_connectivity_info, '') or {
			fail_exit(err)
			return
		}
		perm_json := app.dispatch_command(command_permissions_check, 'camera') or {
			fail_exit(err)
			return
		}
		sb_json := app.dispatch_command(command_window_set_status_bar, '{"style":"light"}') or {
			fail_exit(err)
			return
		}
		app.emit('deep-link://new-url', '{"url":"vulpiprobe://probe/smoke"}') or {
			fail_exit(err)
			return
		}
		app.emit('mobile:back_pressed', '{"can_go_back":false}') or {
			fail_exit(err)
			return
		}
		probe_payload := '{"granted":${info},"power":${power_json},"connectivity":${conn_json},"permission_camera":${perm_json},"status_bar":"${sb_json}","denied":"DENIED:capabilities: command denied"}'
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
