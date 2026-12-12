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
	assert app.dispatch_command(command_app_ping, 'vulpi')! == 'pong:vulpi'
	app.shutdown()!
	assert app.state == .stopped
	assert backend.destroyed_count() == 1
}

fn test_minimal_permissions_deny_by_default() {
	perms := minimal_permissions()
	assert perms.check(command_app_ping, minimal_window, minimal_origin)
	assert !perms.check('fs.read', minimal_window, minimal_origin)
	assert !perms.check(command_app_ping, minimal_window, 'https://evil.example')
}

fn test_webview_backend_serves_minimal_protocol_asset() {
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name: minimal_window
		url:         '${minimal_origin}/index.html'
		visible:     false
		assets:      {
			'index.html': minimal_html.bytes()
		}
	})!
	_ := build_app(wb)!
	resp := webview.resolve_protocol_uri('vulpi://app/index.html')!
	assert resp.status == 200
	assert resp.body.bytestr().contains('Hello from Vulpi v0.14.0')
}
