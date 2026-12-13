module main

import os
import vulpi.plugins.adapters
import vulpi.plugins.http
import vulpi.runtime
import x.json2

fn make_wb_dir(name string) string {
	dir := os.join_path(os.temp_dir(), 'vulpi_wb_${name}_${os.getpid()}')
	os.rmdir_all(dir) or {}
	return dir
}

fn test_workbench_sse_streaming_and_cancellation() {
	dl_dir := make_wb_dir('sse')
	defer { os.rmdir_all(dl_dir) or {} }
	manifest_file := $embed_file('vulpi.config.json')
	mut backend := &runtime.MockBackend{}
	mut wb := build_app(backend, WorkbenchConfig{
		downloads_dir: dl_dir
		manifest_json: manifest_file.to_string()
	})!
	defer { wb.close() }
	wb.app.run()!

	sse := json2.decode[StreamSseSummary](wb.app.dispatch_command(command_bench_stream_sse,
		'{"channel_id":"test-sse"}')!)!
	assert sse.status_code == 200
	assert sse.chunk_count >= 1
	assert sse.total_bytes > 0
	assert wb.router.channel_count() == 0

	// Mid-stream http.cancel cancels cleanly and leaves 0 active streams
	assert wb.app.dispatch_command(command_bench_cancel_stream, '')! == 'cancelled'
	assert wb.stream_mgr.active_count() == 0
	wb.app.shutdown()!
}

fn test_workbench_atomic_download_guards_and_binary_ipc() {
	dl_dir := make_wb_dir('dl')
	defer { os.rmdir_all(dl_dir) or {} }
	mut backend := &runtime.MockBackend{}
	mut wb := build_app(backend, WorkbenchConfig{
		downloads_dir: dl_dir
	})!
	defer { wb.close() }
	wb.app.run()!

	res := json2.decode[http.DownloadResult](wb.app.dispatch_command(command_bench_download_atomic,
		'{"filename":"sub/artifact.bin","endpoint":"/artifact.bin"}')!)!
	assert res.status_code == 200
	assert res.size > 0
	assert wb.scoped.read('sub/artifact.bin')! == 'vulpi-binary-artifact-v0.15.0'

	// Byte limit exceeded fails closed without leaving partial output
	mut failed_size := false
	wb.app.dispatch_command(command_bench_download_atomic, '{"filename":"too-big.bin","endpoint":"/artifact.bin","max_bytes":5}') or {
		failed_size = true
	}
	assert failed_size
	assert !wb.scoped.exists('too-big.bin')

	// Disallowed MIME content-type fails closed without leaving file
	mut failed_mime := false
	wb.app.dispatch_command(command_bench_download_atomic, '{"filename":"wrong-mime.bin","endpoint":"/bad-mime"}') or {
		failed_mime = true
	}
	assert failed_mime
	assert !wb.scoped.exists('wrong-mime.bin')

	// Binary IPC staged at vulpi://ipc-bin/
	bin := json2.decode[BinaryIpcSummary](wb.app.dispatch_command(command_bench_binary_ipc,
		'')!)!
	assert bin.uri == 'vulpi://ipc-bin/bench-bin-1'
	assert bin.bytes_len == 6
	assert wb.binary_store.get('bench-bin-1')!.data.len == 6

	wb.app.shutdown()!
}

fn test_workbench_opener_and_idle_integration() {
	dl_dir := make_wb_dir('sig')
	defer { os.rmdir_all(dl_dir) or {} }
	mut backend := &runtime.MockBackend{}
	mut wb := build_app(backend, WorkbenchConfig{
		downloads_dir: dl_dir
	})!
	defer { wb.close() }
	wb.app.run()!

	sig := json2.decode[SystemSignalsSummary](wb.app.dispatch_command(command_bench_system_signals,
		'')!)!
	assert sig.opener_https_valid
	assert sig.opener_js_rejected
	assert sig.user_idle_json == '250'
	assert sig.active_streams == 0

	// Adapter commands also dispatch cleanly
	assert wb.app.dispatch_command(adapters.command_idle_user_idle_ms, '')! == '250'
	assert wb.app.dispatch_command(adapters.command_opener_open_url, 'https://vulpi-apps.github.io/')! == 'ok'

	wb.app.shutdown()!
}
