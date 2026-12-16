module main

import vulpi.runtime
import vulpi.webview

fn test_build_app_lifecycle_with_mock_backend() {
	mut backend := &runtime.MockBackend{}
	mut app := build_app(backend)!
	assert app.state == .init
	app.run()!
	assert app.is_running()
	assert backend.created_count() == 1

	info := app.dispatch_command(command_os_info, '')!
	assert info.contains('"os_name"')

	pwr := app.dispatch_command(command_power_info, '')!
	assert pwr.contains('"battery_percent"') || pwr.contains('"on_battery"')

	conn := app.dispatch_command(command_connectivity_info, '')!
	assert conn.contains('"online"')

	cam := app.dispatch_command(command_permissions_check, 'camera')!
	assert cam.contains('"permission":"camera"')
	assert cam.contains('"state":"granted"') || cam.contains('"state":"unsupported"')

	mic := app.dispatch_command(command_permissions_check, 'microphone')!
	assert mic.contains('"permission":"microphone"')
	assert mic.contains('"state":"denied"')
	assert mic.contains('denied by capability policy')

	sb := app.dispatch_command(command_window_set_status_bar, 'light')!
	assert sb == 'ok'

	done := app.dispatch_command(command_probe_done, '{"granted":${info},"power":${pwr},"connectivity":${conn},"permission_camera":${cam},"status_bar":"${sb}","denied":"DENIED:capability denied"}')!
	assert done == 'ok'

	app.shutdown()!
	assert app.state == .stopped
	assert backend.destroyed_count() == 1
}

fn test_mobile_probe_permissions_deny_by_default() {
	perms := mobile_probe_permissions()
	assert perms.check(command_os_info, mobile_probe_window, mobile_probe_origin)
	assert perms.check(command_power_info, mobile_probe_window, mobile_probe_origin)
	assert perms.check(command_connectivity_info, mobile_probe_window, mobile_probe_origin)
	assert perms.check(command_permissions_check, mobile_probe_window, mobile_probe_origin)
	assert perms.check(command_window_set_status_bar, mobile_probe_window, mobile_probe_origin)
	assert perms.check(command_probe_done, mobile_probe_window, mobile_probe_origin)
	assert !perms.check('fs.read', mobile_probe_window, mobile_probe_origin)
	assert !perms.check(command_os_info, mobile_probe_window, 'https://evil.example')
}

fn test_validate_probe_report_rejects_missing_denial() {
	validate_probe_report('{"granted":"linux","denied":"unexpected"}') or {
		assert err.msg().contains('expected denied fs.read result')
		return
	}
	assert false, 'expected validate_probe_report to reject missing DENIED prefix'
}

fn test_webview_backend_serves_mobile_probe_asset() {
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name: mobile_probe_window
		url:         '${mobile_probe_origin}/index.html'
		origin:      mobile_probe_origin
		app_id:      'dev.vulpi.mobileprobe'
		perms:       mobile_probe_permissions()
		visible:     false
		assets:      {
			'index.html': mobile_probe_html.bytes()
		}
	})!
	_ := build_app(wb)!
	resp := webview.resolve_protocol_uri('vulpi://app/index.html')!
	assert resp.status == 200
	body := resp.body.bytestr()
	assert body.contains('Vulpi Mobile Probe')
	assert body.contains('--vulpi-safe-area-top')
}
