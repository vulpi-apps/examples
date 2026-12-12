// Core sandboxed AI app hosting, isolated per-app MultiRootFs roots,
// `sandboxapp://` custom URI scheme + fail-closed SchemeGate (503 -> 200),
// ContentRuleList blocking, origin-sealed IPC, and OS confinement checks
// for Reference App B (`ai-app-playground`).
module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.plugins.confinement
import vulpi.plugins.fs
import vulpi.plugins.log
import vulpi.runtime
import vulpi.webview
import x.json2

pub const playground_window = 'main'
pub const playground_origin = 'vulpi://app'
pub const sandbox_scheme = 'sandboxapp'

pub const command_playground_deploy = 'playground.deploy_app'
pub const command_playground_list = 'playground.list_apps'
pub const command_playground_probe_scheme = 'playground.probe_scheme'
pub const command_playground_audit = 'playground.audit_isolation'
pub const command_playground_confinement = 'playground.confinement_report'

// PlaygroundConfig configures the isolated apps workspace directory.
pub struct PlaygroundConfig {
pub:
	workspace_dir string
	manifest_json string
}

// DeployAppInput specifies the target isolated app ID and generated HTML.
pub struct DeployAppInput {
pub:
	app_id string
	html   string
}

// DeployedAppInfo describes one isolated app's roots and `sandboxapp://` URI.
pub struct DeployedAppInfo {
pub:
	app_id       string
	uri          string
	app_root     string
	cache_root   string
	resource_dir string
}

// ProbeSchemeInput asks to test `sandboxapp://` (optionally toggling SchemeGate).
pub struct ProbeSchemeInput {
pub:
	app_id    string = 'pomodoro-card'
	test_gate bool
}

// ProbeSchemeResult captures fail-closed `503` vs ready `200` status codes.
pub struct ProbeSchemeResult {
pub:
	uri          string
	gated_status int
	ready_status int
	csp          string
	body_bytes   int
}

// IsolationAuditResult verifies native content blocking, navigation, and IPC isolation.
pub struct IsolationAuditResult {
pub:
	remote_script_blocked   bool
	websocket_blocked       bool
	sandbox_asset_allowed   bool
	external_nav_blocked    bool
	javascript_url_blocked  bool
	popup_blocked           bool
	sandbox_origin_ipc_deny bool
	host_origin_ipc_allow   bool
}

// ConfinementReportSummary summarizes probed OS primitives and fail-closed policy validation.
pub struct ConfinementReportSummary {
pub:
	os                    string
	landlock_abi          int
	landlock_fs           bool
	seccomp_bpf           bool
	process_groups        bool
	rlimits               bool
	seatbelt_exec         bool
	job_objects           bool
	mandatory_fail_closed string
	seatbelt_preview_len  int
}

// PlaygroundApp bundles the runtime `App`, isolated app roots, `ProtocolRegistry`,
// `SchemeGate`, and `PermissionSet`.
@[heap]
pub struct PlaygroundApp {
pub mut:
	app           runtime.App
	router        ipc.Router
	perms         capabilities.PermissionSet
	workspace_dir string
	logger        log.Logger
	proto         &webview.ProtocolRegistry
	ads           adapters.Adapters
	wb            &runtime.WebviewBackend = unsafe { nil }
	apps          map[string]DeployedAppInfo
}

// playground_default_permissions grants host commands exclusively to `vulpi://app`.
pub fn playground_default_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for cmd in [
		command_playground_deploy,
		command_playground_list,
		command_playground_probe_scheme,
		command_playground_audit,
		command_playground_confinement,
		adapters.command_confinement_capabilities,
	] {
		perms.grant(capabilities.Capability{
			window:  playground_window
			command: cmd
			scopes:  [playground_origin]
		})
	}
	return perms
}

fn sanitize_app_id(raw string) !string {
	trimmed := raw.trim_space().to_lower()
	if trimmed == '' {
		return error('playground: app_id must not be empty')
	}
	for ch in trimmed {
		ok := (ch >= `a` && ch <= `z`) || (ch >= `0` && ch <= `9`) || ch == `-` || ch == `_`
		if !ok {
			return error('playground: app_id "${raw}" contains unsafe character')
		}
	}
	return trimmed
}

// isolated_root_config creates isolated `app`, `cache`, and `resource` directories for `app_id`.
pub fn isolated_root_config(workspace_dir string, app_id string) !fs.RootConfig {
	id := sanitize_app_id(app_id)!
	base := os.join_path(workspace_dir, id)
	app_dir := os.join_path(base, 'app')
	cache_dir := os.join_path(base, 'cache')
	res_dir := os.join_path(base, 'resource')
	os.mkdir_all(app_dir)!
	os.mkdir_all(cache_dir)!
	os.mkdir_all(res_dir)!
	return fs.RootConfig{
		app_id:         'sandbox-${id}'
		app_dir:        app_dir
		app_data_dir:   app_dir
		app_config_dir: app_dir
		app_cache_dir:  cache_dir
		app_log_dir:    cache_dir
		cache_dir:      cache_dir
		config_dir:     app_dir
		data_dir:       app_dir
		resource_dir:   res_dir
		home_dir:       app_dir
		temp_dir:       cache_dir
	}
}

// build_app constructs `PlaygroundApp` over `backend`, installing the fail-closed
// `sandboxapp://` custom scheme handler and `ContentRuleList` guard.
pub fn build_app(backend runtime.Backend, cfg PlaygroundConfig) !&PlaygroundApp {
	os.mkdir_all(cfg.workspace_dir)!
	root_fs := fs.new_scoped_fs(cfg.workspace_dir)!

	mut perms := playground_default_permissions()
	if cfg.manifest_json.trim_space() != '' {
		manifest := capabilities.load_manifest_json(cfg.manifest_json)!
		perms = manifest.to_permission_set()
	}

	app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi AI App Playground'
		title:  'Vulpi AI App Playground'
		width:  1180
		height: 780
	}, backend)!

	mut logger := log.new_logger(.info)
	mut router := ipc.new_router()
	mut proto := webview.new_protocol_registry()

	ads := adapters.new_adapters(root_fs, mut logger, perms, playground_window, playground_origin)
	ads.register(mut router)

	mut pg := &PlaygroundApp{
		app:           app
		router:        router
		perms:         perms
		workspace_dir: cfg.workspace_dir
		logger:        logger
		proto:         proto
		ads:           ads
	}

	mut b := backend
	if mut b is runtime.WebviewBackend {
		pg.wb = b
		b.bind_window_adapters(ads)
		pg.install_sandbox_scheme(mut webview.default_protocol_registry())!
	}
	pg.install_sandbox_scheme(mut pg.proto)!

	_ := pg.deploy_isolated_app('pomodoro-card', '<!doctype html><meta charset="utf-8"><title>Pomodoro Card</title><h2>Pomodoro Card</h2><p>Isolated inside sandboxapp://localhost/pomodoro-card/index.html</p><script src="https://tracker.example/beacon.js"></script>')!
	pg.register_commands()!
	return pg
}

fn (mut p PlaygroundApp) install_sandbox_scheme(mut reg webview.ProtocolRegistry) ! {
	_ = reg.set_scheme_gate(sandbox_scheme, true)
	mut self_ref := p
	reg.register_scheme_handler(sandbox_scheme, fn [mut self_ref] (req webview.ProtocolRequest) !webview.ProtocolResponse {
		if req.host != '' && req.host != 'localhost' {
			return webview.ProtocolResponse{
				status:    403
				reason:    'Forbidden'
				mime_type: 'text/plain; charset=utf-8'
				body:      'Forbidden sandbox host'.bytes()
			}
		}
		clean := webview.clean_protocol_path(req.path) or {
			return webview.ProtocolResponse{
				status:    403
				reason:    'Forbidden'
				mime_type: 'text/plain; charset=utf-8'
				body:      'Unsafe sandbox path'.bytes()
			}
		}
		parts := clean.split('/')
		if parts.len < 1 || parts[0] == '' {
			return webview.ProtocolResponse{
				status:    404
				reason:    'Not Found'
				mime_type: 'text/plain; charset=utf-8'
				body:      'Missing app id'.bytes()
			}
		}
		app_id := sanitize_app_id(parts[0]) or {
			return webview.ProtocolResponse{
				status:    403
				reason:    'Forbidden'
				mime_type: 'text/plain; charset=utf-8'
				body:      'Invalid app id'.bytes()
			}
		}
		rel := if parts.len > 1 { parts[1..].join('/') } else { 'index.html' }
		rc := isolated_root_config(self_ref.workspace_dir, app_id)!
		mr := fs.new_multi_root_fs(rc)
		app_fs := mr.fs_for('app')!
		if !app_fs.exists(rel) {
			return webview.ProtocolResponse{
				status:    404
				reason:    'Not Found'
				mime_type: 'text/plain; charset=utf-8'
				body:      'Not found'.bytes()
			}
		}
		data := app_fs.read_bytes(rel)!
		return webview.ProtocolResponse{
			status:    200
			reason:    'OK'
			mime_type: webview.mime_type_for_path(rel)
			body:      data
			headers:   {
				'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline' sandboxapp:; script-src 'unsafe-inline' sandboxapp:; img-src sandboxapp: data:; connect-src 'none'"
				'X-Content-Type-Options':  'nosniff'
				'Cache-Control':           'no-store'
			}
		}
	})!
	// Mark ready only after scheme handler + isolation CSP are installed.
	reg.mark_scheme_ready(sandbox_scheme)
}

// deploy_isolated_app writes an untrusted AI-generated HTML bundle into its
// isolated per-app `MultiRootFs` directory without crossing into other apps.
pub fn (mut p PlaygroundApp) deploy_isolated_app(app_id string, html string) !DeployedAppInfo {
	id := sanitize_app_id(app_id)!
	rc := isolated_root_config(p.workspace_dir, id)!
	mr := fs.new_multi_root_fs(rc)
	app_fs := mr.fs_for('app')!
	app_fs.write_bytes_atomic('index.html', html.bytes(), 0o600)!
	info := DeployedAppInfo{
		app_id:       id
		uri:          '${sandbox_scheme}://localhost/${id}/index.html'
		app_root:     rc.app_dir
		cache_root:   rc.cache_dir
		resource_dir: rc.resource_dir
	}
	p.apps[id] = info
	return info
}

// audit_isolation evaluates ContentRuleList, navigation, popup, and IPC origin sealing.
pub fn (p &PlaygroundApp) audit_isolation(app_id string) IsolationAuditResult {
	id := sanitize_app_id(app_id) or { 'pomodoro-card' }
	top_url := '${sandbox_scheme}://localhost/${id}/index.html'
	rules := webview.default_child_frame_block_rules_json()
	sandbox_cfg := webview.Config{
		url:                     top_url
		allow_remote_navigation: false
		disable_webrtc:          true
		disable_link_preconnect: true
		content_rules_json:      rules
	}
	return IsolationAuditResult{
		remote_script_blocked:   webview.is_request_blocked_by_rules(rules, 'https://tracker.example/beacon.js',
			'script', top_url)
		websocket_blocked:       webview.is_request_blocked_by_rules(rules, 'wss://c2.example/ws',
			'raw', top_url)
		sandbox_asset_allowed:   !webview.is_request_blocked_by_rules(rules, '${sandbox_scheme}://localhost/${id}/app.js',
			'script', top_url)
		external_nav_blocked:    !webview.check_navigation('https://evil.example/phish',
			sandbox_cfg)
		javascript_url_blocked:  !webview.check_navigation('javascript:alert(1)', sandbox_cfg)
		popup_blocked:           !webview.should_allow_popup('https://evil.example/pop',
			sandbox_cfg)
		sandbox_origin_ipc_deny: !p.perms.check(command_playground_deploy, playground_window,
			'${sandbox_scheme}://localhost')
		host_origin_ipc_allow:   p.perms.check(command_playground_deploy, playground_window,
			playground_origin)
	}
}

// confinement_report probes host OS primitives and validates a fail-closed policy.
pub fn (p &PlaygroundApp) confinement_report(app_id string) ConfinementReportSummary {
	caps := confinement.capabilities()
	id := sanitize_app_id(app_id) or { 'pomodoro-card' }
	rc := isolated_root_config(p.workspace_dir, id) or { fs.default_root_config(id) }
	policy := confinement.ConfinementPolicy{
		mandatory:             true
		read_paths:            [rc.resource_dir]
		write_paths:           [rc.app_dir, rc.cache_dir]
		allow_network:         false
		deny_raw_sockets:      true
		deny_ptrace:           true
		isolate_process_group: true
		close_inherited_fds:   true
	}
	sbpl := confinement.build_seatbelt_profile(policy)
	// Demonstrate fail-closed validation when an incompatible port rule is supplied.
	mut fail_msg := 'validated'
	bad_policy := confinement.ConfinementPolicy{
		mandatory:         true
		allow_network:     false
		allowed_tcp_ports: [u16(443)]
	}
	confinement.validate_policy(bad_policy) or { fail_msg = err.msg() }
	return ConfinementReportSummary{
		os:                    caps.os
		landlock_abi:          caps.landlock_abi
		landlock_fs:           caps.landlock_fs
		seccomp_bpf:           caps.seccomp_bpf
		process_groups:        caps.process_groups
		rlimits:               caps.rlimits
		seatbelt_exec:         caps.seatbelt_exec
		job_objects:           caps.job_objects
		mandatory_fail_closed: fail_msg
		seatbelt_preview_len:  sbpl.len
	}
}

fn (mut p PlaygroundApp) register_cmd(command string, handler ipc.Handler) ! {
	p.router.register(command, handler)
	p.app.register_command_handler(command, fn [handler, command] (arg string) !string {
		return handler(ipc.new_message('app', command, arg))
	})!
	if p.wb != unsafe { nil } {
		p.wb.grant_capability(capabilities.Capability{
			window:  playground_window
			command: command
			scopes:  [playground_origin]
		})
		p.wb.register_command(command, handler)
	}
}

fn (mut p PlaygroundApp) register_commands() ! {
	mut pg := p
	p.app.register_command_handler(adapters.command_confinement_capabilities, fn [pg] (arg string) !string {
		return pg.router.dispatch(ipc.new_message('app', adapters.command_confinement_capabilities,
			arg))
	})!
	if p.wb != unsafe { nil } {
		p.wb.grant_capability(capabilities.Capability{
			window:  playground_window
			command: adapters.command_confinement_capabilities
			scopes:  [playground_origin]
		})
		p.wb.register_command(adapters.command_confinement_capabilities, fn [pg] (msg ipc.Message) !string {
			return pg.router.dispatch(msg)
		})
	}

	p.register_cmd(command_playground_deploy, fn [mut pg] (msg ipc.Message) !string {
		inp := json2.decode[DeployAppInput](msg.payload) or {
			return error('playground: invalid DeployAppInput: ${err.msg()}')
		}
		info := pg.deploy_isolated_app(inp.app_id, inp.html)!
		return json2.encode(info)
	})!

	p.register_cmd(command_playground_list, fn [mut pg] (_msg ipc.Message) !string {
		mut list := []DeployedAppInfo{cap: pg.apps.len}
		mut ids := pg.apps.keys()
		ids.sort()
		for id in ids {
			list << pg.apps[id]
		}
		return json2.encode(list)
	})!

	p.register_cmd(command_playground_probe_scheme, fn [mut pg] (msg ipc.Message) !string {
		mut inp := ProbeSchemeInput{}
		if msg.payload.trim_space() != '' {
			inp = json2.decode[ProbeSchemeInput](msg.payload) or {
				return error('playground: invalid ProbeSchemeInput: ${err.msg()}')
			}
		}
		id := sanitize_app_id(inp.app_id)!
		uri := '${sandbox_scheme}://localhost/${id}/index.html'
		mut gated_status := 200
		if inp.test_gate {
			_ = pg.proto.set_scheme_gate(sandbox_scheme, true)
			r503 := pg.proto.resolve_uri(uri)!
			gated_status = r503.status
			pg.proto.mark_scheme_ready(sandbox_scheme)
		}
		r200 := pg.proto.resolve_uri(uri)!
		return json2.encode(ProbeSchemeResult{
			uri:          uri
			gated_status: gated_status
			ready_status: r200.status
			csp:          r200.headers['Content-Security-Policy'] or { '' }
			body_bytes:   r200.body.len
		})
	})!

	p.register_cmd(command_playground_audit, fn [mut pg] (msg ipc.Message) !string {
		mut app_id := 'pomodoro-card'
		if msg.payload.trim_space().starts_with('{') {
			inp := json2.decode[ProbeSchemeInput](msg.payload) or { ProbeSchemeInput{} }
			if inp.app_id != '' {
				app_id = inp.app_id
			}
		}
		return json2.encode(pg.audit_isolation(app_id))
	})!

	p.register_cmd(command_playground_confinement, fn [mut pg] (msg ipc.Message) !string {
		mut app_id := 'pomodoro-card'
		if msg.payload.trim_space().starts_with('{') {
			inp := json2.decode[ProbeSchemeInput](msg.payload) or { ProbeSchemeInput{} }
			if inp.app_id != '' {
				app_id = inp.app_id
			}
		}
		return json2.encode(pg.confinement_report(app_id))
	})!
}
