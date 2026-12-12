module main

import os
import vulpi.capabilities
import vulpi.runtime
import vulpi.webview

fn make_test_data_dir(name string) string {
	dir := os.join_path(os.temp_dir(), 'vulpi_notes_${name}_${os.getpid()}')
	os.rmdir_all(dir) or {}
	return dir
}

fn test_notes_persist_across_app_restart_with_mock_backend() {
	data_dir := make_test_data_dir('restart')
	defer { os.rmdir_all(data_dir) or {} }
	mut backend := &runtime.MockBackend{}
	mut app := build_app(backend, data_dir)!
	app.run()!
	assert app.dispatch_command(command_notes_save, 'First note')! == 'ok'
	assert app.dispatch_command(command_notes_save, 'Second note')! == 'ok'
	assert app.dispatch_command(command_notes_list, '')! == 'First note\nSecond note'
	app.shutdown()!
	assert backend.created_count() == 1
	assert backend.destroyed_count() == 1

	mut restarted_backend := &runtime.MockBackend{}
	mut restarted := build_app(restarted_backend, data_dir)!
	restarted.run()!
	assert restarted.dispatch_command(command_notes_list, '')! == 'First note\nSecond note'
	restarted.shutdown()!
}

fn test_notes_save_rejects_empty() {
	data_dir := make_test_data_dir('empty')
	defer { os.rmdir_all(data_dir) or {} }
	mut store := new_notes_store(data_dir)!
	store.save('   ') or {
		assert err.msg().contains('must not be empty')
		reopened := new_notes_store(data_dir)!
		assert reopened.count() == 0
		return
	}
	assert false, 'expected empty note to be denied'
}

fn test_notes_capability_denied_without_grant() {
	perms := capabilities.new_permission_set()
	require_capability(perms, command_notes_save) or {
		assert err.msg().contains('capability denied')
		require_capability(perms, command_notes_list) or {
			assert err.msg().contains('capability denied')
			return
		}
		assert false, 'expected notes.list to be denied without grant'
	}
	assert false, 'expected notes.save to be denied without grant'
}

fn test_notes_webview_backend_serves_embedded_html() {
	data_dir := make_test_data_dir('wv')
	defer { os.rmdir_all(data_dir) or {} }
	html_file := $embed_file('index.html')
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name: notes_window
		url:         '${notes_origin}/index.html'
		visible:     false
		assets:      {
			'index.html': html_file.to_bytes()
		}
	})!
	_ := build_app(wb, data_dir)!
	resp := webview.resolve_protocol_uri('vulpi://app/index.html')!
	assert resp.status == 200
	assert resp.body.bytestr().contains('Vulpi Notes')
}
