module main

import os
import vulpi.plugins.fs
import vulpi.runtime
import vulpi.webview
import x.json2

fn make_pg_dir(name string) string {
	dir := os.join_path(os.temp_dir(), 'vulpi_pg_${name}_${os.getpid()}')
	os.rmdir_all(dir) or {}
	return dir
}

fn test_playground_scheme_gate_503_then_200_and_app_isolation() {
	ws := make_pg_dir('gate')
	defer { os.rmdir_all(ws) or {} }
	manifest_file := $embed_file('vulpi.config.json')
	mut backend := &runtime.MockBackend{}
	mut pg := build_app(backend, PlaygroundConfig{
		workspace_dir: ws
		manifest_json: manifest_file.to_string()
	})!
	pg.app.run()!

	// Deploy a second isolated app
	dep := json2.decode[DeployedAppInfo](pg.app.dispatch_command(command_playground_deploy,
		'{"app_id":"notes-widget","html":"<h1>Widget 2</h1>"}')!)!
	assert dep.uri == 'sandboxapp://localhost/notes-widget/index.html'
	assert dep.app_root != pg.apps['pomodoro-card'].app_root

	// Probe SchemeGate: 503 while gated -> 200 once ready
	probe := json2.decode[ProbeSchemeResult](pg.app.dispatch_command(command_playground_probe_scheme,
		'{"app_id":"notes-widget","test_gate":true}')!)!
	assert probe.gated_status == 503
	assert probe.ready_status == 200
	assert probe.csp.contains("connect-src 'none'")
	assert probe.body_bytes > 0

	// Cross-app traversal fails closed
	mut traversal_denied := false
	pg.proto.resolve_uri('sandboxapp://localhost/notes-widget/../../pomodoro-card/index.html') or {
		assert err.msg().contains('traversal')
		traversal_denied = true
	}
	assert traversal_denied

	// Symlink or host mismatch fails closed
	r_host := pg.proto.resolve_uri('sandboxapp://evil.example/notes-widget/index.html')!
	assert r_host.status == 403

	// MultiRootFs isolates each app's app/cache/resource roots
	rc_a := isolated_root_config(ws, 'pomodoro-card')!
	mr_a := fs.new_multi_root_fs(rc_a)
	assert mr_a.fs_for('app')!.exists('index.html')
	assert !mr_a.fs_for('cache')!.exists('index.html')

	pg.app.shutdown()!
}

fn test_playground_isolation_audit_and_confinement_fail_closed() {
	ws := make_pg_dir('audit')
	defer { os.rmdir_all(ws) or {} }
	mut backend := &runtime.MockBackend{}
	mut pg := build_app(backend, PlaygroundConfig{
		workspace_dir: ws
	})!
	pg.app.run()!

	audit := json2.decode[IsolationAuditResult](pg.app.dispatch_command(command_playground_audit,
		'{"app_id":"pomodoro-card"}')!)!
	assert audit.remote_script_blocked
	assert audit.websocket_blocked
	assert audit.sandbox_asset_allowed
	assert audit.external_nav_blocked
	assert audit.javascript_url_blocked
	assert audit.popup_blocked
	assert audit.sandbox_origin_ipc_deny
	assert audit.host_origin_ipc_allow

	confine := json2.decode[ConfinementReportSummary](pg.app.dispatch_command(command_playground_confinement,
		'{"app_id":"pomodoro-card"}')!)!
	assert confine.os != ''
	assert confine.mandatory_fail_closed.contains('allowed_tcp_ports')
	assert confine.seatbelt_preview_len > 0

	pg.app.shutdown()!
}

fn test_playground_rejects_unsafe_app_id_and_webview_rules() {
	sanitize_app_id('../escape') or {
		assert err.msg().contains('unsafe character')
		rules := webview.default_child_frame_block_rules_json()
		assert rules.contains('block')
		return
	}
	assert false, 'expected unsafe app_id rejection'
}
