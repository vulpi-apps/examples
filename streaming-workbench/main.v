// Reference App C: Vulpi Streaming Workbench.
//
// Demonstrates `http.stream` SSE/chunk streaming over `ipc.Channel`,
// `http.cancel` cancellation, direct-to-disk atomic `0600` `http.download`
// with byte/MIME limits, `vulpi://ipc-bin/` binary IPC, and `opener`/`idle`
// integration against a deterministic loopback fixture server.
module main

import os
import vulpi.plugins.paths
import vulpi.runtime

fn default_workbench_dir(is_smoke bool) string {
	if is_smoke {
		dir := os.join_path(os.temp_dir(), 'vulpi-workbench-smoke-${os.getpid()}')
		os.rmdir_all(dir) or {}
		return dir
	}
	res := paths.new_path_resolver('dev.vulpi.streaming_workbench')
	base := if res.app_data_dir() != '' { res.app_data_dir() } else { os.temp_dir() }
	return os.join_path(base, 'downloads')
}

// fail_exit prints a structured error message and exits with a non-zero status.
fn fail_exit(err IError) {
	eprintln(err.msg())
	code := err.code()
	exit(if code > 0 { code } else { 1 })
}

fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	downloads_dir := default_workbench_dir(is_smoke)
	manifest_file := $embed_file('vulpi.config.json')
	index_file := $embed_file('ui/index.html')
	styles_file := $embed_file('ui/styles.css')
	app_js_file := $embed_file('ui/app.js')

	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                wb_window
		url:                        '${wb_origin}/index.html'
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

	mut workbench := build_app(wb, WorkbenchConfig{
		downloads_dir: downloads_dir
		manifest_json: manifest_file.to_string()
	}) or {
		fail_exit(err)
		return
	}

	workbench.app.run() or {
		workbench.close()
		fail_exit(err)
		return
	}
	if is_smoke {
		defer {
			workbench.close()
			os.rmdir_all(downloads_dir) or {}
		}
		sse_res := workbench.app.dispatch_command(command_bench_stream_sse, '{"channel_id":"smoke-sse"}') or {
			fail_exit(err)
			return
		}
		dl_res := workbench.app.dispatch_command(command_bench_download_atomic, '{"filename":"smoke.bin"}') or {
			fail_exit(err)
			return
		}
		bin_res := workbench.app.dispatch_command(command_bench_binary_ipc, '') or {
			fail_exit(err)
			return
		}
		sig_res := workbench.app.dispatch_command(command_bench_system_signals, '') or {
			fail_exit(err)
			return
		}
		workbench.app.shutdown() or {
			fail_exit(err)
			return
		}
		println('streaming-workbench: smoke ok sse=${sse_res} dl=${dl_res} bin=${bin_res} sig=${sig_res}')
		return
	}
	wb.run() or {
		workbench.close()
		fail_exit(err)
	}
}
