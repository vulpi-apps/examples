module main

import vulpi.capabilities
import vulpi.runtime
import vulpi.webview

fn test_build_app_renders_markdown_via_mock_backend() {
	mut backend := &runtime.MockBackend{}
	mut app, _ := build_app(backend)!
	app.run()!
	out := app.dispatch_command(command_markdown_render, '# Vulpi\n\nHello **V**')!
	assert out == '<h1>Vulpi</h1>\n<p>Hello <strong>V</strong></p>'
	app.shutdown()!
	assert app.state == .stopped
	assert backend.created_count() == 1
	assert backend.destroyed_count() == 1
}

fn test_render_checked_denies_without_capability() {
	perms := capabilities.new_permission_set()
	render_checked(perms, '# Secret') or {
		assert err.msg().contains('denied')
		return
	}
	assert false, 'expected capability denial'
}

fn test_webview_backend_registers_editor_asset() {
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name: md_window
		url:         '${md_origin}/index.html'
		visible:     false
		assets:      {
			'index.html': editor_html.bytes()
		}
	})!
	_, _ := build_app(wb)!
	resp := webview.resolve_protocol_uri('vulpi://app/index.html')!
	assert resp.status == 200
	assert resp.body.bytestr().contains('Vulpi Markdown Editor')
}
