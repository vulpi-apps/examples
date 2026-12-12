// Reference App A: Vulpi Multimedia Studio.
//
// Demonstrates `asset://` local media playback with HTTP `206 Range` seeking,
// `capabilities.GrantRegistry` dynamic file grants & revocation, atomic
// `fs.export_file`, native window/monitor telemetry, and clean headless exit.
module main

import os
import vulpi.plugins.paths
import vulpi.runtime

fn default_multimedia_dirs(is_smoke bool) (string, string) {
	if is_smoke {
		base := os.join_path(os.temp_dir(), 'vulpi-multimedia-smoke-${os.getpid()}')
		os.rmdir_all(base) or {}
		return os.join_path(base, 'media'), os.join_path(base, 'exports')
	}
	res := paths.new_path_resolver('dev.vulpi.multimedia_studio')
	base := if res.app_data_dir() != '' { res.app_data_dir() } else { os.temp_dir() }
	return os.join_path(base, 'media'), os.join_path(base, 'exports')
}

// fail_exit prints a structured error message and exits with a non-zero status.
fn fail_exit(err IError) {
	eprintln(err.msg())
	code := err.code()
	exit(if code > 0 { code } else { 1 })
}

fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	media_dir, export_dir := default_multimedia_dirs(is_smoke)
	manifest_file := $embed_file('vulpi.config.json')
	index_file := $embed_file('ui/index.html')
	styles_file := $embed_file('ui/styles.css')
	app_js_file := $embed_file('ui/app.js')

	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                studio_window
		url:                        '${studio_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		drag_drop_enabled:          true
		custom_schemes:             ['asset']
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

	mut studio := build_app(wb, MultimediaConfig{
		media_dir:     media_dir
		export_dir:    export_dir
		manifest_json: manifest_file.to_string()
	}) or {
		fail_exit(err)
		return
	}

	studio.app.run() or {
		fail_exit(err)
		return
	}
	if is_smoke {
		defer { os.rmdir_all(os.dir(media_dir)) or {} }
		media_json := studio.app.dispatch_command(command_studio_list_media, '') or {
			fail_exit(err)
			return
		}
		seek_json := studio.app.dispatch_command(command_studio_seek_range, '{"name":"sine_440hz.wav","range":"bytes=0-15"}') or {
			fail_exit(err)
			return
		}
		exported := studio.app.dispatch_command(command_studio_export_media, '{"name":"spectrum.svg"}') or {
			fail_exit(err)
			return
		}
		telemetry := studio.app.dispatch_command(command_studio_window_telemetry, '') or {
			fail_exit(err)
			return
		}
		studio.app.shutdown() or {
			fail_exit(err)
			return
		}
		println('multimedia-studio: smoke ok media=${media_json.len} seek=${seek_json} exported="${exported}" telemetry=${telemetry}')
		return
	}
	wb.run() or { fail_exit(err) }
}
