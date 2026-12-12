// Example ipc-echo demonstrates real `vulpi.ipc.Router`, `vulpi.ipc.CommandSpec`,
// and deny-by-default `vulpi.capabilities.PermissionSet` over `vulpi.runtime`.
//
// `main.v` launches a `runtime.WebviewBackend` serving `vulpi://app/index.html`
// so the web UI can invoke `echo` through `window.__vulpi__.invoke`, while
// `main_test.v` exercises the router, permissions, and `runtime.MockBackend`.
module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.runtime

const echo_window = 'main'
const echo_origin = 'vulpi://app'
const command_echo = 'echo'

const echo_html = '<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Vulpi IPC Echo</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 2rem; background: #0f172a; color: #e2e8f0; }
  main { max-width: 36rem; padding: 1.5rem; border-radius: 12px; background: #1e293b; border: 1px solid #334155; }
  form { display: flex; gap: 0.5rem; margin-bottom: 1rem; }
  input { flex: 1; padding: 0.5rem; border-radius: 8px; border: 1px solid #475569; background: #0f172a; color: #f8fafc; }
  button { padding: 0.5rem 1rem; border-radius: 8px; border: none; background: #f97316; color: #0f172a; font-weight: 600; cursor: pointer; }
  pre { background: #0f172a; padding: 0.75rem; border-radius: 8px; }
</style>
</head>
<body>
<main>
  <h1>Vulpi IPC Echo</h1>
  <form id="echo-form">
    <input id="payload" type="text" value="hello from vulpi">
    <button type="submit">Invoke echo</button>
  </form>
  <pre id="result">Waiting...</pre>
</main>
<script>
const form = document.getElementById("echo-form");
const input = document.getElementById("payload");
const result = document.getElementById("result");
form.addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    result.textContent = await window.__vulpi__.invoke("echo", input.value);
  } catch (err) {
    result.textContent = "Error: " + err.message;
  }
});
</script>
</body>
</html>'

// echo_permissions grants only `echo` for `echo_window` and `echo_origin`.
pub fn echo_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	perms.grant(capabilities.Capability{
		window:  echo_window
		command: command_echo
		scopes:  [echo_origin]
	})
	return perms
}

// echo_command_spec returns the typed `ipc.CommandSpec` descriptor for `echo`.
pub fn echo_command_spec() ipc.CommandSpec {
	return ipc.CommandSpec{
		command:         command_echo
		description:     'Echoes a string payload back with an echo: prefix.'
		capability:      command_echo
		payload_format:  'text'
		input_type_name: 'EchoInput'
		input_fields:    [
			ipc.FieldSpec{
				name:        'payload'
				kind:        .string_type
				description: 'Text to echo back'
			},
		]
		output_kind:     .string_type
	}
}

// build_echo_router registers `echo` and its `CommandSpec` on a real
// `ipc.Router`, gated by `perms` for `(window, origin)`.
pub fn build_echo_router(perms capabilities.PermissionSet, window string, origin string) !ipc.Router {
	mut router := ipc.new_router()
	router.register_spec(echo_command_spec())!
	router.register(command_echo, fn [perms, window, origin] (msg ipc.Message) !string {
		if !perms.check(command_echo, window, origin) {
			return error('capabilities: command "${command_echo}" denied')
		}
		return 'echo:${msg.payload}'
	})
	return router
}

// dispatch_checked checks `perms` before dispatching `msg` through `router`.
pub fn dispatch_checked(router ipc.Router, perms capabilities.PermissionSet, window string, origin string, msg ipc.Message) !string {
	if !perms.check(msg.command, window, origin) {
		return error('capabilities: command "${msg.command}" denied')
	}
	return router.dispatch(msg)
}

// build_app constructs the IPC echo runtime application over `backend`.
pub fn build_app(backend runtime.Backend) !runtime.App {
	mut app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi IPC Echo'
		title:  'Vulpi IPC Echo'
		width:  720
		height: 480
	}, backend)!
	perms := echo_permissions()
	router := build_echo_router(perms, echo_window, echo_origin)!
	app.register_command_handler(command_echo, fn [router, perms] (arg string) !string {
		return dispatch_checked(router, perms, echo_window, echo_origin, ipc.new_message('app',
			command_echo, arg))
	})!
	mut b := backend
	if mut b is runtime.WebviewBackend {
		b.grant_capability(capabilities.Capability{
			window:  echo_window
			command: command_echo
			scopes:  [echo_origin]
		})
		b.register_command(command_echo, fn [perms] (msg ipc.Message) !string {
			if !perms.check(command_echo, echo_window, echo_origin) {
				return error('capabilities: command "${command_echo}" denied')
			}
			return 'echo:${msg.payload}'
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
		window_name:                echo_window
		url:                        '${echo_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		assets:                     {
			'index.html': echo_html.bytes()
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
		res := app.dispatch_command(command_echo, 'hello') or {
			fail_exit(err)
			return
		}
		app.shutdown() or {
			fail_exit(err)
			return
		}
		println('ipc-echo: smoke ok result=${res} state=${app.state}')
		return
	}
	wb.run() or { fail_exit(err) }
}
