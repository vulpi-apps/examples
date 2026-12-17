// Reference mobile showcase demonstrating Vulpi v0.18.0 P0 mobile plugins
// (`haptics`, `share`, `biometrics`), runtime OS permissions, status-bar
// styling, safe-area CSS custom properties, `asset://` HTTP 206 range media,
// `BinaryStore` (`vulpi://ipc-bin/`), and deep-link / back-navigation events.
module main

import os
import vulpi.plugins.adapters
import vulpi.plugins.biometrics
import vulpi.plugins.camera
import vulpi.plugins.geolocation
import vulpi.plugins.haptics
import vulpi.plugins.keyboard
import vulpi.plugins.paths
import vulpi.plugins.share
import vulpi.runtime

fn default_showcase_dir(is_smoke bool) string {
	if is_smoke {
		dir := os.join_path(os.temp_dir(), 'vulpi-mobile-showcase-smoke-${os.getpid()}')
		os.rmdir_all(dir) or {}
		return dir
	}
	res := paths.new_path_resolver('dev.vulpi.mobileshowcase')
	base := if res.app_data_dir() != '' { res.app_data_dir() } else { os.temp_dir() }
	return os.join_path(base, 'data')
}

fn fail_exit(err IError) {
	eprintln(err.msg())
	code := err.code()
	exit(if code > 0 { code } else { 1 })
}

fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	data_dir := default_showcase_dir(is_smoke)
	manifest_file := $embed_file('vulpi.config.json')
	index_file := $embed_file('ui/index.html')
	styles_file := $embed_file('ui/styles.css')
	app_js_file := $embed_file('ui/app.js')

	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                showcase_window
		url:                        '${showcase_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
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

	mut sc := build_app(wb, ShowcaseConfig{
		data_dir:      data_dir
		manifest_json: manifest_file.to_string()
	}) or {
		fail_exit(err)
		return
	}
	defer { sc.close() }

	sc.app.run() or {
		fail_exit(err)
		return
	}
	if is_smoke {
		defer { os.rmdir_all(data_dir) or {} }
		haptics.set_driver_for_test(fn (_kind int, _duration_ms int) ! {})
		share.set_driver_for_test(fn () bool {
			return true
		}, fn (_req share.ShareRequest) !share.ShareResult {
			return share.ShareResult{
				shared:   true
				platform: 'smoke'
			}
		})
		biometrics.set_driver_for_test(fn () biometrics.BiometricAvailability {
			return biometrics.BiometricAvailability{
				available:     true
				enrolled:      true
				biometry_type: 'biometric'
			}
		}, fn (_req biometrics.AuthRequest) !biometrics.AuthResult {
			return biometrics.AuthResult{
				authenticated: true
			}
		})
		geolocation.set_driver_for_test(fn (_opts geolocation.PositionOptions) !geolocation.Position {
			return geolocation.Position{
				latitude:  37.7749
				longitude: -122.4194
				accuracy:  5.0
			}
		}, none, none)
		keyboard.set_driver_for_test(fn () ! {}, fn () ! {}, fn (_mode keyboard.ResizeMode) ! {})
		camera.set_driver_for_test(none, none, fn (_opts camera.BarcodeOptions) !camera.BarcodeResult {
			return camera.BarcodeResult{
				value:  'https://vulpi.dev'
				format: 'qr'
			}
		})
		defer {
			haptics.set_driver_for_test(none)
			share.set_driver_for_test(none, none)
			biometrics.set_driver_for_test(none, none)
			geolocation.set_driver_for_test(none, none, none)
			keyboard.set_driver_for_test(none, none, none)
			camera.set_driver_for_test(none, none, none)
		}

		hap := sc.app.dispatch_command(adapters.command_haptics_impact, '{"style":"medium"}') or {
			fail_exit(err)
			return
		}
		shr := sc.app.dispatch_command(adapters.command_share_share, '{"title":"Showcase","text":"Smoke"}') or {
			fail_exit(err)
			return
		}
		bio := sc.app.dispatch_command(adapters.command_biometrics_authenticate, '{"reason":"Smoke"}') or {
			fail_exit(err)
			return
		}
		geo := sc.app.dispatch_command(adapters.command_geolocation_get_current_position, '{"enable_high_accuracy":true}') or {
			fail_exit(err)
			return
		}
		kbd := sc.app.dispatch_command(adapters.command_keyboard_set_resize_mode, '{"mode":"body"}') or {
			fail_exit(err)
			return
		}
		cam := sc.app.dispatch_command(adapters.command_camera_scan_barcode, '{"formats":["qr"]}') or {
			fail_exit(err)
			return
		}
		rng := sc.app.dispatch_command(command_showcase_range_probe, '{"range":"bytes=0-15"}') or {
			fail_exit(err)
			return
		}
		bin := sc.app.dispatch_command(command_showcase_binary_roundtrip, '{"label":"smoke"}') or {
			fail_exit(err)
			return
		}
		sum := sc.app.dispatch_command(command_showcase_summary, '') or {
			fail_exit(err)
			return
		}
		sc.app.emit('deep-link://new-url', '{"url":"vulpishowcase://demo/item"}') or {
			fail_exit(err)
			return
		}
		sc.app.emit('mobile:back_pressed', '{"can_go_back":true}') or {
			fail_exit(err)
			return
		}
		sc.app.shutdown() or {
			fail_exit(err)
			return
		}
		println('mobile-showcase: smoke ok haptics=${hap} share=${shr} bio=${bio} geo=${geo} kbd=${kbd} cam=${cam} range=${rng} bin=${bin} sum=${sum}')
		return
	}
	wb.run() or { fail_exit(err) }
}
