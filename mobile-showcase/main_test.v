module main

import os
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.plugins.biometrics
import vulpi.plugins.camera
import vulpi.plugins.geolocation
import vulpi.plugins.haptics
import vulpi.plugins.keyboard
import vulpi.plugins.share
import vulpi.runtime
import vulpi.webview

fn temp_showcase_dir(suffix string) string {
	dir := os.join_path(os.temp_dir(), 'vulpi-mobile-showcase-test-${os.getpid()}-${suffix}')
	os.rmdir_all(dir) or {}
	return dir
}

fn test_showcase_lifecycle_and_asset_binary_flows() {
	dir := temp_showcase_dir('lifecycle')
	defer { os.rmdir_all(dir) or {} }

	manifest := os.read_file(os.join_path(@VMODROOT, 'vulpi.config.json')) or { '' }
	mut backend := &runtime.MockBackend{}
	mut sc := build_app(backend, ShowcaseConfig{
		data_dir:      dir
		manifest_json: manifest
	})!
	defer { sc.close() }

	assert sc.app.state == .init
	sc.app.run()!
	assert sc.app.is_running()
	assert backend.created_count() == 1

	// HTTP 206 Range playback probe on bundled WAV chime asset
	rng := sc.app.dispatch_command(command_showcase_range_probe, '{"range":"bytes=0-15"}')!
	assert rng.contains('"status":206')
	assert rng.contains('"slice_len":16')
	assert rng.contains('52494646') // RIFF header hex

	// BinaryStore round-trip
	bin := sc.app.dispatch_command(command_showcase_binary_roundtrip, '{"label":"unit"}')!
	assert bin.contains('"matches":true')
	assert bin.contains('vulpi://ipc-bin/showcase-unit')

	// Runtime permission & status bar via MockShowcaseMobileHost
	cam := sc.app.dispatch_command(adapters.command_permissions_check, '{"permission":"camera"}')!
	assert cam.contains('"permission":"camera"')
	sb := sc.app.dispatch_command(adapters.command_window_set_status_bar, '{"style":"dark","background":"#111827","overlay":false,"visible":true}')!
	assert sb == 'ok'

	snap := sc.app.dispatch_command(adapters.command_webview_capture_snapshot, '{"format":"png","quality":90}')!
	assert snap.contains('"format":"png"')
	assert snap.contains('"mime_type":"image/png"')
	assert snap.contains('"bytes_len":8')

	sum := sc.app.dispatch_command(command_showcase_summary, '')!
	assert sum.contains('"chime_asset_url":"asset://')

	sc.app.shutdown()!
	assert sc.app.state == .stopped
	assert backend.destroyed_count() == 1
}

fn test_showcase_p0_plugins_fail_closed_and_driver_hooks() {
	dir := temp_showcase_dir('plugins')
	defer { os.rmdir_all(dir) or {} }

	mut backend := &runtime.MockBackend{}
	mut sc := build_app(backend, ShowcaseConfig{
		data_dir: dir
	})!
	defer { sc.close() }
	sc.app.run()!
	defer { sc.app.shutdown() or {} }

	// Fail-closed desktop defaults before drivers are installed
	if _ := sc.app.dispatch_command(adapters.command_haptics_impact, '{"style":"heavy"}') {
		assert false, 'expected haptics.impact to fail closed without mobile driver on desktop'
	}
	if _ := sc.app.dispatch_command(adapters.command_share_share, '{"title":"Hi","text":"Body"}') {
		assert false, 'expected share.share to fail closed without share driver on desktop'
	}
	if _ := sc.app.dispatch_command(adapters.command_biometrics_authenticate, '{"reason":"Test"}') {
		assert false, 'expected biometrics.authenticate to fail closed without biometric driver on desktop'
	}

	// Deterministic driver-backed verification
	mut haptic_calls := 0
	mut h_ref := &haptic_calls
	haptics.set_driver_for_test(fn [mut h_ref] (_kind int, _duration_ms int) ! {
		(*h_ref)++
	})
	share.set_driver_for_test(fn () bool {
		return true
	}, fn (req share.ShareRequest) !share.ShareResult {
		return share.ShareResult{
			shared:   req.title != ''
			platform: 'mock'
		}
	})
	biometrics.set_driver_for_test(fn () biometrics.BiometricAvailability {
		return biometrics.BiometricAvailability{
			available:     true
			enrolled:      true
			biometry_type: 'face_id'
		}
	}, fn (req biometrics.AuthRequest) !biometrics.AuthResult {
		return biometrics.AuthResult{
			authenticated: req.reason.len > 0
		}
	})
	defer {
		haptics.set_driver_for_test(none)
		share.set_driver_for_test(none, none)
		biometrics.set_driver_for_test(none, none)
	}

	assert sc.app.dispatch_command(adapters.command_haptics_impact, '{"style":"heavy"}')! == '{"ok":true}'
	assert haptic_calls == 1
	shr := sc.app.dispatch_command(adapters.command_share_share, '{"title":"Vulpi","text":"Hello"}')!
	assert shr.contains('"shared":true')
	assert shr.contains('"platform":"mock"')
	bio_avail := sc.app.dispatch_command(adapters.command_biometrics_is_available, '')!
	assert bio_avail.contains('"biometry_type":"face_id"')
	bio_auth := sc.app.dispatch_command(adapters.command_biometrics_authenticate, '{"reason":"Unlock"}')!
	assert bio_auth.contains('"authenticated":true')
}

fn test_showcase_p1_plugins_and_snapshot_fail_closed_and_driver_hooks() {
	dir := temp_showcase_dir('p1')
	defer { os.rmdir_all(dir) or {} }

	mut backend := &runtime.MockBackend{}
	mut sc := build_app(backend, ShowcaseConfig{
		data_dir: dir
	})!
	defer { sc.close() }
	sc.app.run()!
	defer { sc.app.shutdown() or {} }

	// Fail-closed desktop defaults before P1 drivers are installed
	if _ := sc.app.dispatch_command(adapters.command_geolocation_get_current_position, '{}') {
		assert false, 'expected geolocation to fail closed without mobile driver on desktop'
	}
	if _ := sc.app.dispatch_command(adapters.command_keyboard_show, '') {
		assert false, 'expected keyboard.show to fail closed without mobile driver on desktop'
	}
	if _ := sc.app.dispatch_command(adapters.command_camera_capture_photo, '{}') {
		assert false, 'expected camera.capture_photo to fail closed without mobile driver on desktop'
	}
	if _ := sc.app.dispatch_command(adapters.command_webview_capture_snapshot, '{"format":"bmp"}') {
		assert false, 'expected capture_snapshot to reject invalid format'
	}

	geolocation.set_driver_for_test(fn (_opts geolocation.PositionOptions) !geolocation.Position {
		return geolocation.Position{
			latitude:  37.7749
			longitude: -122.4194
			accuracy:  5.0
		}
	}, fn (_opts geolocation.PositionOptions, cb geolocation.WatchCallback) !string {
		cb(geolocation.WatchUpdate{
			watch_id: 'w-1'
			position: geolocation.Position{
				latitude:  37.775
				longitude: -122.4195
			}
		})
		return 'w-1'
	}, fn (watch_id string) !bool {
		return watch_id == 'w-1'
	})
	keyboard.set_driver_for_test(fn () ! {}, fn () ! {}, fn (_mode keyboard.ResizeMode) ! {})
	camera.set_driver_for_test(fn (_opts camera.CaptureOptions) !camera.CaptureResult {
		return camera.CaptureResult{
			assets: [
				camera.MediaAsset{
					path:      '/sandbox/shot.jpg'
					mime_type: 'image/jpeg'
				},
			]
		}
	}, fn (_opts camera.PickOptions) !camera.CaptureResult {
		return camera.CaptureResult{
			assets: [
				camera.MediaAsset{
					path:      '/sandbox/pick.png'
					mime_type: 'image/png'
				},
			]
		}
	}, fn (_opts camera.BarcodeOptions) !camera.BarcodeResult {
		return camera.BarcodeResult{
			value:  'https://vulpi.dev'
			format: 'qr'
		}
	})
	defer {
		geolocation.set_driver_for_test(none, none, none)
		keyboard.set_driver_for_test(none, none, none)
		camera.set_driver_for_test(none, none, none)
	}

	geo := sc.app.dispatch_command(adapters.command_geolocation_get_current_position, '{"enable_high_accuracy":true}')!
	assert geo.contains('37.7749')
	w := sc.app.dispatch_command(adapters.command_geolocation_watch_position, '{"channel_id":"geo-smoke"}')!
	assert w.contains('"watch_id":"w-1"')
	clr := sc.app.dispatch_command(adapters.command_geolocation_clear_watch, '{"watch_id":"w-1"}')!
	assert clr.contains('"cleared":true')

	assert sc.app.dispatch_command(adapters.command_keyboard_show, '')! == '{"ok":true}'
	kbd_mode := sc.app.dispatch_command(adapters.command_keyboard_set_resize_mode, '{"mode":"ionic"}')!
	assert kbd_mode.contains('"mode":"ionic"')
	assert sc.app.dispatch_command(adapters.command_keyboard_hide, '')! == '{"ok":true}'

	photo := sc.app.dispatch_command(adapters.command_camera_capture_photo, '{"quality":90}')!
	assert photo.contains('/sandbox/shot.jpg')
	picked := sc.app.dispatch_command(adapters.command_camera_pick_image, '{"limit":2}')!
	assert picked.contains('/sandbox/pick.png')
	qr := sc.app.dispatch_command(adapters.command_camera_scan_barcode, '{"formats":["qr"]}')!
	assert qr.contains('https://vulpi.dev')
}

fn test_showcase_deny_by_default_capabilities() {
	dir := temp_showcase_dir('caps')
	defer { os.rmdir_all(dir) or {} }

	mut backend := &runtime.MockBackend{}
	mut sc := build_app(backend, ShowcaseConfig{
		data_dir: dir
	})!
	defer { sc.close() }

	assert !sc.perms.check('fs.read', showcase_window, showcase_origin)
	assert !sc.perms.check('webview.permission.microphone', showcase_window, showcase_origin)
	assert !sc.perms.check(adapters.command_haptics_impact, showcase_window, 'https://evil.example')

	// Unpermitted adapter command fails closed even when registered on router
	sc.router.dispatch(ipc.new_message(showcase_origin, adapters.command_fs_read, '/etc/passwd')) or {
		assert err.msg().contains('capability denied')
		return
	}
	assert false, 'expected fs.read to be denied by capability policy'
}

fn test_showcase_serves_embedded_ui_with_safe_area_css() {
	dir := temp_showcase_dir('assets')
	defer { os.rmdir_all(dir) or {} }

	index_file := $embed_file('ui/index.html')
	styles_file := $embed_file('ui/styles.css')
	app_js_file := $embed_file('ui/app.js')
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name: showcase_window
		url:         '${showcase_origin}/index.html'
		origin:      showcase_origin
		app_id:      'dev.vulpi.mobileshowcase'
		perms:       showcase_default_permissions()
		visible:     false
		assets:      {
			'index.html': index_file.to_bytes()
			'styles.css': styles_file.to_bytes()
			'app.js':     app_js_file.to_bytes()
		}
	})!
	mut sc := build_app(wb, ShowcaseConfig{
		data_dir: dir
	})!
	defer { sc.close() }

	css_resp := webview.resolve_protocol_uri('vulpi://app/styles.css')!
	assert css_resp.status == 200
	assert css_resp.body.bytestr().contains('--vulpi-safe-area-top')
}
