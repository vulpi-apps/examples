module main

import os
import vulpi.runtime
import vulpi.webview
import x.json2

fn make_media_dirs(name string) (string, string, string) {
	base := os.join_path(os.temp_dir(), 'vulpi_mm_${name}_${os.getpid()}')
	os.rmdir_all(base) or {}
	return base, os.join_path(base, 'media'), os.join_path(base, 'exports')
}

fn test_multimedia_studio_fixtures_and_range_seeking() {
	base, media_dir, export_dir := make_media_dirs('range')
	defer { os.rmdir_all(base) or {} }
	manifest_file := $embed_file('vulpi.config.json')
	mut backend := &runtime.MockBackend{}
	mut studio := build_app(backend, MultimediaConfig{
		media_dir:     media_dir
		export_dir:    export_dir
		manifest_json: manifest_file.to_string()
	})!
	studio.app.run()!
	assert studio.app.is_running()

	items := json2.decode[[]MediaItem](studio.app.dispatch_command(command_studio_list_media,
		'')!)!
	assert items.len == 3
	wav := items.filter(it.name == 'sine_440hz.wav')[0]
	assert wav.mime_type == 'audio/wav'
	assert wav.asset_url.starts_with('asset://localhost/')

	// Verify 206 Partial Content RIFF header seek
	probe := json2.decode[RangeProbeResult](studio.app.dispatch_command(command_studio_seek_range,
		'{"name":"sine_440hz.wav","range":"bytes=0-11"}')!)!
	assert probe.status == 206
	assert probe.slice_len == 12
	assert probe.content_range.starts_with('bytes 0-11/')
	assert probe.preview_hex.starts_with('52494646') // "RIFF"

	// Out-of-bounds range returns 416 cleanly
	probe_416 := json2.decode[RangeProbeResult](studio.app.dispatch_command(command_studio_seek_range,
		'{"name":"sine_440hz.wav","range":"bytes=9999999-"}')!)!
	assert probe_416.status == 416

	studio.app.shutdown()!
	assert studio.app.state == .stopped
}

fn test_multimedia_studio_grant_revocation_blocks_asset_access() {
	base, media_dir, export_dir := make_media_dirs('revoke')
	defer { os.rmdir_all(base) or {} }
	mut backend := &runtime.MockBackend{}
	mut studio := build_app(backend, MultimediaConfig{
		media_dir:  media_dir
		export_dir: export_dir
	})!
	studio.app.run()!

	wav_url := studio.items['sine_440hz.wav'].asset_url
	r200 := studio.proto.resolve_request(webview.ProtocolRequest{
		uri:    wav_url
		method: 'GET'
	})!
	assert r200.status == 200

	assert studio.app.dispatch_command(command_studio_revoke_media, '{"name":"sine_440hz.wav"}')! == 'revoked'
	r403 := studio.proto.resolve_request(webview.ProtocolRequest{
		uri:    wav_url
		method: 'GET'
	})!
	assert r403.status == 403

	// Re-grant restores asset:// access
	_ := studio.app.dispatch_command(command_studio_grant_media, '{"name":"sine_440hz.wav"}')!
	new_url := studio.items['sine_440hz.wav'].asset_url
	r_restored := studio.proto.resolve_request(webview.ProtocolRequest{
		uri:    new_url
		method: 'GET'
	})!
	assert r_restored.status == 200
	studio.app.shutdown()!
}

fn test_multimedia_studio_export_and_window_telemetry() {
	base, media_dir, export_dir := make_media_dirs('export')
	defer { os.rmdir_all(base) or {} }
	mut backend := &runtime.MockBackend{}
	mut studio := build_app(backend, MultimediaConfig{
		media_dir:  media_dir
		export_dir: export_dir
	})!
	studio.app.run()!

	exported := studio.app.dispatch_command(command_studio_export_media, '{"name":"spectrum.svg"}')!
	assert os.is_file(exported)
	assert os.read_file(exported)!.contains('<svg')

	tel := json2.decode[WindowTelemetryPayload](studio.app.dispatch_command(command_studio_window_telemetry,
		'')!)!
	assert tel.window_state == 'shown'
	assert tel.width == 1160
	assert tel.drag_drop

	assert studio_menu_items().len == 2
	studio.app.shutdown()!
}
