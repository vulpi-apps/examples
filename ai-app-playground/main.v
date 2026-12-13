// Reference App B: Vulpi AI Application Playground.
//
// Demonstrates hosting untrusted AI-generated HTML apps under a custom
// `sandboxapp://` URI scheme with fail-closed `SchemeGate` (`503 -> 200`),
// isolated per-app roots, `ContentRuleList` network isolation, origin-sealed
// IPC, and `plugins.confinement` capability inspection.
module main

import os
import vulpi.plugins.paths
import vulpi.runtime
import vulpi.webview

fn default_playground_dir(is_smoke bool) string {
	if is_smoke {
		dir := os.join_path(os.temp_dir(), 'vulpi-playground-smoke-${os.getpid()}')
		os.rmdir_all(dir) or {}
		return dir
	}
	res := paths.new_path_resolver('dev.vulpi.ai_app_playground')
	base := if res.app_data_dir() != '' { res.app_data_dir() } else { os.temp_dir() }
	return os.join_path(base, 'sandbox-apps')
}

// fail_exit prints a structured error message and exits with a non-zero status.
fn fail_exit(err IError) {
	eprintln(err.msg())
	code := err.code()
	exit(if code > 0 { code } else { 1 })
}

fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	workspace_dir := default_playground_dir(is_smoke)
	manifest_file := $embed_file('vulpi.config.json')
	index_file := $embed_file('ui/index.html')
	styles_file := $embed_file('ui/styles.css')
	app_js_file := $embed_file('ui/app.js')

	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                playground_window
		url:                        '${playground_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		custom_schemes:             [sandbox_scheme]
		content_rules_json:         webview.default_child_frame_block_rules_json()
		disable_link_preconnect:    true
		disable_webrtc:             true
		manifest_json:              manifest_file.to_string()
		assets:                     {
			'index.html': index_file.to_bytes()
			'styles.css': styles_file.to_bytes()
			'app.js':     app_js_file.to_bytes()
		}
	}) or {
		fail_exit(err)
		return
	}

	mut pg := build_app(wb, PlaygroundConfig{
		workspace_dir: workspace_dir
		manifest_json: manifest_file.to_string()
	}) or {
		fail_exit(err)
		return
	}

	pg.app.run() or {
		fail_exit(err)
		return
	}
	if is_smoke {
		defer { os.rmdir_all(workspace_dir) or {} }
		scheme_res := pg.app.dispatch_command(command_playground_probe_scheme, '{"app_id":"pomodoro-card","test_gate":true}') or {
			fail_exit(err)
			return
		}
		audit_res := pg.app.dispatch_command(command_playground_audit, '{"app_id":"pomodoro-card"}') or {
			fail_exit(err)
			return
		}
		confine_res := pg.app.dispatch_command(command_playground_confinement, '{"app_id":"pomodoro-card"}') or {
			fail_exit(err)
			return
		}
		pg.app.shutdown() or {
			fail_exit(err)
			return
		}
		println('ai-app-playground: smoke ok scheme=${scheme_res} audit=${audit_res} confine=${confine_res}')
		return
	}
	wb.run() or { fail_exit(err) }
}
