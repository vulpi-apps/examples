module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.log
import vulpi.runtime
import vulpi.webview
import x.json2

fn make_studio_dirs(name string) (string, string, string) {
	base := os.join_path(os.temp_dir(), 'vulpi_studio_${name}_${os.getpid()}')
	os.rmdir_all(base) or {}
	return base, os.join_path(base, 'notes'), os.join_path(base, 'storage')
}

fn test_studio_lifecycle_notes_crud_and_prefs() {
	base, notes_dir, storage_dir := make_studio_dirs('crud')
	defer { os.rmdir_all(base) or {} }
	manifest_file := $embed_file('vulpi.config.json')
	mut backend := &runtime.MockBackend{}
	mut studio := build_app(backend, StudioConfig{
		workspace_dir: notes_dir
		storage_dir:   storage_dir
		manifest_json: manifest_file.to_string()
	})!
	studio.app.run()!
	assert studio.app.is_running()
	assert backend.created_count() == 1

	assert studio.app.dispatch_command(command_studio_save_note, '{"name":"roadmap.md","content":"# Roadmap\\nShip v0.14.0"}')! == 'ok'
	list_raw := studio.app.dispatch_command(command_studio_list_notes, '')!
	names := json2.decode[[]string](list_raw)!
	assert 'welcome.md' in names
	assert 'roadmap.md' in names

	read_back := studio.app.dispatch_command(command_studio_read_note, '{"name":"roadmap.md"}')!
	assert read_back.contains('Ship v0.14.0')

	assert studio.app.dispatch_command(command_studio_pref_set, '{"key":"theme","value":"light"}')! == 'ok'
	assert studio.app.dispatch_command(command_studio_pref_get, '{"key":"theme"}')! == 'light'

	assert studio.app.dispatch_command(command_studio_delete_note, '{"name":"roadmap.md"}')! == 'ok'
	list_after := json2.decode[[]string](studio.app.dispatch_command(command_studio_list_notes, '')!)!
	assert 'roadmap.md' !in list_after

	studio.app.shutdown()!
	assert studio.app.state == .stopped
	assert backend.destroyed_count() == 1
}

fn test_studio_streaming_channel_and_binary_export() {
	base, notes_dir, storage_dir := make_studio_dirs('stream')
	defer { os.rmdir_all(base) or {} }
	mut backend := &runtime.MockBackend{}
	mut studio := build_app(backend, StudioConfig{
		workspace_dir: notes_dir
		storage_dir:   storage_dir
	})!
	studio.app.run()!
	for i in 1 .. 6 {
		_ := studio.app.dispatch_command(command_studio_save_note, '{"name":"n${i}.md","content":"Note ${i}"}')!
	}
	summary_json := studio.app.dispatch_command(command_studio_stream_export, '{"channel_id":"exp-1"}')!
	summary := json2.decode[StreamExportSummary](summary_json)!
	assert summary.channel_id == 'exp-1'
	assert summary.note_count == 6
	assert summary.total_bytes > 0
	assert summary.binary_uri == 'vulpi://ipc-bin/bundle-exp-1'
	assert studio.router.channel_count() == 0
	bin := studio.binary_store.get('bundle-exp-1')!
	assert bin.data.bytestr().contains('<!-- welcome.md -->')
	studio.app.shutdown()!
}

fn test_studio_system_telemetry_and_log_redaction() {
	base, notes_dir, storage_dir := make_studio_dirs('sys')
	defer { os.rmdir_all(base) or {} }
	mut backend := &runtime.MockBackend{}
	mut studio := build_app(backend, StudioConfig{
		workspace_dir: notes_dir
		storage_dir:   storage_dir
	})!
	studio.app.run()!
	sys_raw := studio.app.dispatch_command(command_studio_system_info, '')!
	sys := json2.decode[SystemTelemetry](sys_raw)!
	assert sys.os_name != ''
	assert sys.cpu_cores > 0
	assert sys.pid > 0

	studio.logger.info('auth check', [
		log.Field{
			key:   'token'
			value: 'super-secret-value'
		},
	])
	assert studio.logger.lines.last().contains('[REDACTED]')
	assert !studio.logger.lines.last().contains('super-secret-value')
	studio.app.shutdown()!
}

fn test_studio_capability_denials_and_path_traversal_fail_closed() {
	base, notes_dir, storage_dir := make_studio_dirs('sec')
	defer { os.rmdir_all(base) or {} }
	mut backend := &runtime.MockBackend{}
	mut studio := build_app(backend, StudioConfig{
		workspace_dir: notes_dir
		storage_dir:   storage_dir
	})!
	studio.app.run()!
	studio.app.dispatch_command(command_studio_read_note, '{"name":"../etc/passwd"}') or {
		assert err.msg().contains('traversal')
		studio.perms.revoke(capabilities.Capability{
			window:  studio_window
			command: command_studio_save_note
			scopes:  [studio_origin]
		})
		assert !studio.perms.check(command_studio_save_note, studio_window, studio_origin)
		studio.app.shutdown()!
		return
	}
	assert false, 'expected path traversal rejection'
}

fn test_studio_command_specs_and_webview_assets() {
	base, notes_dir, storage_dir := make_studio_dirs('specs')
	defer { os.rmdir_all(base) or {} }
	manifest_file := $embed_file('vulpi.config.json')
	index_file := $embed_file('ui/index.html')
	styles_file := $embed_file('ui/styles.css')
	app_js_file := $embed_file('ui/app.js')

	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:   studio_window
		url:           '${studio_origin}/index.html'
		visible:       false
		manifest_json: manifest_file.to_string()
		assets:        {
			'index.html': index_file.to_bytes()
			'styles.css': styles_file.to_bytes()
			'app.js':     app_js_file.to_bytes()
		}
	})!
	studio := build_app(wb, StudioConfig{
		workspace_dir: notes_dir
		storage_dir:   storage_dir
		manifest_json: manifest_file.to_string()
	})!

	ts := ipc.generate_typescript_bindings(studio.router.specs())
	assert ts.contains('export interface SystemTelemetry')
	assert ts.contains('async studioStreamExport(input: StreamExportInput): Promise<StreamExportSummary>')
	schema_json := ipc.export_json_schema(studio.router.specs())
	assert schema_json.contains('studio.stream_export')

	resp_html := webview.resolve_protocol_uri('vulpi://app/index.html')!
	assert resp_html.status == 200
	assert resp_html.body.bytestr().contains('Desktop Notes Studio')
	resp_css := webview.resolve_protocol_uri('vulpi://app/styles.css')!
	assert resp_css.status == 200
	resp_js := webview.resolve_protocol_uri('vulpi://app/app.js')!
	assert resp_js.status == 200
}

fn test_studio_native_menu_tray_and_dialog_configs() {
	tray_cfg := studio_tray_config()
	tray_cfg.validate()!
	menus := native_menu_items()
	assert menus.len == 2
	assert menus[0].label == 'File'
	ctx := studio_context_menu_items()
	assert ctx.len == 3
	dlg := open_workspace_dialog_options()
	assert dlg.kind == .folder
}
