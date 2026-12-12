// Desktop Notes Studio — Flagship Vulpi v0.14.0 reference application.
//
// Exercises:
// - `runtime.WebviewBackend` (`main.v`) vs `runtime.MockBackend` (`main_test.v`)
// - `vulpi://app/` embedded frontend assets + `vulpi.config.json` manifest
// - Typed `ipc.CommandSpec`, `ipc.Channel` streaming, and `vulpi://ipc-bin/`
// - `capabilities.PermissionSet` deny-by-default security
// - Non-reserved plugins (`fs`, `storage`, `osinfo`, `log`, `process_info`)
// - Native desktop integration (`webview.MenuItem`, `pick_path`, `run_with_tray`)
module main

import os
import vulpi.ipc
import vulpi.plugins.osinfo
import vulpi.runtime
import vulpi.webview

fn default_studio_dirs(is_smoke bool) (string, string) {
	if is_smoke {
		base := os.join_path(os.temp_dir(), 'vulpi-studio-smoke-${os.getpid()}')
		os.rmdir_all(base) or {}
		return os.join_path(base, 'notes'), os.join_path(base, 'storage')
	}
	dirs := osinfo.standard_dirs()
	base := if dirs.data_dir != '' { dirs.data_dir } else { os.temp_dir() }
	root := os.join_path(base, 'vulpi-desktop-notes-studio')
	return os.join_path(root, 'notes'), os.join_path(root, 'storage')
}

// fail_exit prints a structured error message and exits with a non-zero status.
fn fail_exit(err IError) {
	eprintln(err.msg())
	code := err.code()
	exit(if code > 0 { code } else { 1 })
}

fn run_native_tray_or_menu_host(mut studio StudioApp, wb &runtime.WebviewBackend, with_tray bool) {
	wv_cfg := wb.build_webview_config('Vulpi Desktop Notes Studio', 1120, 740)
	mut view := webview.create(wv_cfg) or {
		fail_exit(err)
		return
	}
	webview.attach_view_bridge(mut view, mut studio.router, studio.perms, studio_window,
		studio_origin) or {
		webview.close_view(mut view) or {}
		fail_exit(err)
		return
	}
	view.set_menu(native_menu_items()) or {
		webview.close_view(mut view) or {}
		fail_exit(err)
		return
	}
	if with_tray {
		webview.run_with_tray(mut view, studio_tray_config()) or {
			webview.close_view(mut view) or {}
			fail_exit(err)
			return
		}
		return
	}
	webview.run_view(view) or {
		webview.close_view(mut view) or {}
		fail_exit(err)
		return
	}
	webview.close_view(mut view) or {}
}

fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	use_tray := '--tray' in os.args
	use_native_menu := '--native-menu' in os.args || use_tray

	if '--pick-folder' in os.args {
		picked := webview.pick_path(open_workspace_dialog_options()) or {
			fail_exit(err)
			return
		}
		println('picked cancelled=${picked.cancelled} path="${picked.path}"')
		return
	}

	notes_dir, storage_dir := default_studio_dirs(is_smoke)
	manifest_file := $embed_file('vulpi.config.json')
	index_file := $embed_file('ui/index.html')
	styles_file := $embed_file('ui/styles.css')
	app_js_file := $embed_file('ui/app.js')

	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                studio_window
		url:                        '${studio_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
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

	mut studio := build_app(wb, StudioConfig{
		workspace_dir: notes_dir
		storage_dir:   storage_dir
		manifest_json: manifest_file.to_string()
	}) or {
		fail_exit(err)
		return
	}

	if use_native_menu {
		run_native_tray_or_menu_host(mut studio, wb, use_tray)
		return
	}

	studio.app.run() or {
		fail_exit(err)
		return
	}
	if is_smoke {
		defer { os.rmdir_all(os.dir(notes_dir)) or {} }
		_ := studio.app.dispatch_command(command_studio_save_note, '{"name":"smoke.md","content":"# Smoke\\nVerified"}') or {
			fail_exit(err)
			return
		}
		notes_json := studio.app.dispatch_command(command_studio_list_notes, '') or {
			fail_exit(err)
			return
		}
		export_json := studio.app.dispatch_command(command_studio_stream_export, '{"channel_id":"smoke-stream"}') or {
			fail_exit(err)
			return
		}
		sys_json := studio.app.dispatch_command(command_studio_system_info, '') or {
			fail_exit(err)
			return
		}
		ts_bindings := ipc.generate_typescript_bindings(studio.router.specs())
		studio.app.emit('studio:ready', '{"ok":true}') or {
			fail_exit(err)
			return
		}
		studio.app.shutdown() or {
			fail_exit(err)
			return
		}
		println('desktop-notes-studio: smoke ok notes=${notes_json} export=${export_json} sys_len=${sys_json.len} ts_len=${ts_bindings.len}')
		return
	}
	wb.run() or { fail_exit(err) }
}
