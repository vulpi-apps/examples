// Core multimedia library, deterministic offline media fixtures,
// `asset://` HTTP 206 range seeking, dynamic `GrantRegistry` scoping,
// atomic `fs.export_file`, and native window/menu integration for
// Reference App A (`multimedia-studio`).
module main

import math
import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.plugins.fs
import vulpi.plugins.log
import vulpi.plugins.paths
import vulpi.runtime
import vulpi.webview
import vulpi.window
import x.json2

pub const studio_window = 'main'
pub const studio_origin = 'vulpi://app'

pub const command_studio_list_media = 'studio.list_media'
pub const command_studio_seek_range = 'studio.seek_range'
pub const command_studio_export_media = 'studio.export_media'
pub const command_studio_grant_media = 'studio.grant_media'
pub const command_studio_revoke_media = 'studio.revoke_media'
pub const command_studio_window_telemetry = 'studio.window_telemetry'

// MultimediaConfig configures the media library and export directories.
pub struct MultimediaConfig {
pub:
	media_dir     string
	export_dir    string
	manifest_json string
}

// MediaItem describes one fixture or dropped media file exposed via `asset://`.
pub struct MediaItem {
pub:
	name      string
	path      string
	mime_type string
	size      u64
	asset_url string
}

// RangeProbeInput requests a byte range slice for `name`.
pub struct RangeProbeInput {
pub:
	name  string
	range string = 'bytes=0-15'
}

// RangeProbeResult describes the HTTP 200/206/403/416 `asset://` response.
pub struct RangeProbeResult {
pub:
	url           string
	status        int
	mime_type     string
	content_range string
	slice_len     int
	preview_hex   string
}

// MediaNameInput identifies a media fixture by filename.
pub struct MediaNameInput {
pub:
	name string
}

// WindowTelemetryPayload summarizes native window state and display capabilities.
pub struct WindowTelemetryPayload {
pub:
	window_state string
	width        int
	height       int
	resizable    bool
	drag_drop    bool
	monitor_name string
	gdk_backend  string
	resource_dir string
}

// MultimediaStudioApp bundles `runtime.App`, `GrantRegistry`, `AssetRegistry`,
// `ProtocolRegistry`, `Adapters`, and `ScopedFs`.
@[heap]
pub struct MultimediaStudioApp {
pub mut:
	app        runtime.App
	router     ipc.Router
	perms      capabilities.PermissionSet
	scoped     fs.ScopedFs
	export_dir string
	logger     log.Logger
	grants     &capabilities.GrantRegistry
	assets     &webview.AssetRegistry
	proto      &webview.ProtocolRegistry
	ads        adapters.Adapters
	paths_res  paths.PathResolver
	wb         &runtime.WebviewBackend = unsafe { nil }
	items      map[string]MediaItem
}

// studio_default_permissions returns the deny-by-default capability set.
pub fn studio_default_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for cmd in [
		command_studio_list_media,
		command_studio_seek_range,
		command_studio_export_media,
		command_studio_grant_media,
		command_studio_revoke_media,
		command_studio_window_telemetry,
		adapters.command_asset_register,
		adapters.command_asset_revoke,
		adapters.command_grant_check,
		adapters.command_grant_list,
		adapters.command_grant_revoke,
		adapters.command_fs_export_file,
		adapters.command_window_maximize,
		adapters.command_window_unmaximize,
		adapters.command_window_set_fullscreen,
		adapters.command_window_available_monitors,
	] {
		perms.grant(capabilities.Capability{
			window:  studio_window
			command: cmd
			scopes:  [studio_origin]
		})
	}
	return perms
}

// studio_menu_items defines the native desktop application menu.
pub fn studio_menu_items() []webview.MenuItem {
	return [
		webview.MenuItem{
			kind:     .submenu
			label:    'File'
			children: [
				webview.MenuItem{
					id:    'media_refresh'
					label: 'Refresh Media Library'
				},
				webview.MenuItem{
					id:    'media_export'
					label: 'Export Active Media'
				},
			]
		},
		webview.MenuItem{
			kind:     .submenu
			label:    'Window'
			children: [
				webview.MenuItem{
					id:    'window_fullscreen'
					label: 'Toggle Fullscreen'
				},
			]
		},
	]
}

// generate_wav_fixture builds a deterministic 0.1s 440Hz mono 16-bit PCM WAV file.
pub fn generate_wav_fixture() []u8 {
	sample_rate := 8000
	num_samples := 800
	data_bytes := num_samples * 2
	riff_size := 36 + data_bytes
	mut buf := []u8{cap: 44 + data_bytes}
	buf << 'RIFF'.bytes()
	append_u32_le(mut buf, u32(riff_size))
	buf << 'WAVE'.bytes()
	buf << 'fmt '.bytes()
	append_u32_le(mut buf, 16)
	append_u16_le(mut buf, 1) // PCM
	append_u16_le(mut buf, 1) // Mono
	append_u32_le(mut buf, u32(sample_rate))
	append_u32_le(mut buf, u32(sample_rate * 2))
	append_u16_le(mut buf, 2)
	append_u16_le(mut buf, 16)
	buf << 'data'.bytes()
	append_u32_le(mut buf, u32(data_bytes))
	for i in 0 .. num_samples {
		angle := 2.0 * math.pi * 440.0 * f64(i) / f64(sample_rate)
		sample := i16(math.sin(angle) * 12000.0)
		append_u16_le(mut buf, u16(sample))
	}
	return buf
}

fn append_u16_le(mut buf []u8, v u16) {
	buf << u8(v & 0xff)
	buf << u8((v >> 8) & 0xff)
}

fn append_u32_le(mut buf []u8, v u32) {
	buf << u8(v & 0xff)
	buf << u8((v >> 8) & 0xff)
	buf << u8((v >> 16) & 0xff)
	buf << u8((v >> 24) & 0xff)
}

// generate_svg_fixture returns deterministic vector spectrum artwork.
pub fn generate_svg_fixture() []u8 {
	return '<svg xmlns="http://www.w3.org/2000/svg" width="320" height="140" viewBox="0 0 320 140"><rect width="320" height="140" rx="12" fill="#0f172a"/><rect x="28" y="48" width="24" height="44" rx="4" fill="#fb923c"/><rect x="64" y="24" width="24" height="92" rx="4" fill="#38bdf8"/><rect x="100" y="38" width="24" height="64" rx="4" fill="#fb923c"/><rect x="136" y="18" width="24" height="104" rx="4" fill="#a78bfa"/><rect x="172" y="42" width="24" height="56" rx="4" fill="#34d399"/><rect x="208" y="30" width="24" height="80" rx="4" fill="#fb923c"/><rect x="244" y="52" width="24" height="36" rx="4" fill="#38bdf8"/></svg>'.bytes()
}

// generate_png_fixture returns a valid 1x1 orange PNG image.
pub fn generate_png_fixture() []u8 {
	return [
		u8(0x89),
		0x50,
		0x4e,
		0x47,
		0x0d,
		0x0a,
		0x1a,
		0x0a,
		0x00,
		0x00,
		0x00,
		0x0d,
		0x49,
		0x48,
		0x44,
		0x52,
		0x00,
		0x00,
		0x00,
		0x01,
		0x00,
		0x00,
		0x00,
		0x01,
		0x08,
		0x02,
		0x00,
		0x00,
		0x00,
		0x90,
		0x77,
		0x53,
		0xde,
		0x00,
		0x00,
		0x00,
		0x0c,
		0x49,
		0x44,
		0x41,
		0x54,
		0x08,
		0xd7,
		0x63,
		0xf8,
		0xcf,
		0xc0,
		0x00,
		0x00,
		0x03,
		0x01,
		0x01,
		0x00,
		0x18,
		0xdd,
		0x8d,
		0xb0,
		0x00,
		0x00,
		0x00,
		0x00,
		0x49,
		0x45,
		0x4e,
		0x44,
		0xae,
		0x42,
		0x60,
		0x82,
	]
}

fn ensure_media_fixtures(scoped fs.ScopedFs) ! {
	if !scoped.exists('sine_440hz.wav') {
		scoped.write_bytes_atomic('sine_440hz.wav', generate_wav_fixture(), 0o600)!
	}
	if !scoped.exists('spectrum.svg') {
		scoped.write_bytes_atomic('spectrum.svg', generate_svg_fixture(), 0o600)!
	}
	if !scoped.exists('checker.png') {
		scoped.write_bytes_atomic('checker.png', generate_png_fixture(), 0o600)!
	}
}

// build_app constructs `MultimediaStudioApp` over `backend` (`WebviewBackend`
// in `main.v` and `MockBackend` in `main_test.v`).
pub fn build_app(backend runtime.Backend, cfg MultimediaConfig) !&MultimediaStudioApp {
	os.mkdir_all(cfg.media_dir)!
	os.mkdir_all(cfg.export_dir)!
	scoped := fs.new_scoped_fs(cfg.media_dir)!
	ensure_media_fixtures(scoped)!

	mut perms := studio_default_permissions()
	if cfg.manifest_json.trim_space() != '' {
		manifest := capabilities.load_manifest_json(cfg.manifest_json)!
		perms = manifest.to_permission_set()
	}

	app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Multimedia Studio'
		title:  'Vulpi Multimedia Studio'
		width:  1160
		height: 760
	}, backend)!

	mut logger := log.new_logger(.info)
	mut router := ipc.new_router()
	mut grants := capabilities.new_grant_registry()
	mut assets := webview.new_asset_registry()
	assets.attach_grants(grants, true)
	mut proto := webview.new_protocol_registry()
	assets.install(mut proto, 'asset')!

	ads := adapters.new_adapters(scoped, mut logger, perms, studio_window, studio_origin)
	mut rc := fs.default_root_config('dev.vulpi.multimedia_studio')
	rc.app_dir = scoped.root
	rc.data_dir = cfg.export_dir
	ads.set_root_config(rc)
	ads.set_grants(mut grants)
	ads.register(mut router)

	mut studio := &MultimediaStudioApp{
		app:        app
		router:     router
		perms:      perms
		scoped:     scoped
		export_dir: cfg.export_dir
		logger:     logger
		grants:     grants
		assets:     assets
		proto:      proto
		ads:        ads
		paths_res:  paths.new_path_resolver('dev.vulpi.multimedia_studio')
	}

	mut b := backend
	if mut b is runtime.WebviewBackend {
		studio.wb = b
		b.bind_window_adapters(ads)
		studio.grants = ads.grants()
		studio.assets.attach_grants(studio.grants, true)
		studio.assets.install(mut webview.default_protocol_registry(), 'asset')!
	}

	studio.grant_and_register_all()!
	studio.register_commands()!
	return studio
}

fn (mut s MultimediaStudioApp) grant_and_register_file(name string) !MediaItem {
	canon := s.scoped.canonical_path(name)!
	_ := s.grants.grant(capabilities.GrantRequest{
		path:       canon
		mode:       .read
		webview_id: studio_window
	})!
	entry := s.assets.register_asset(webview.RegisterAssetOptions{
		path:       canon
		webview_id: studio_window
	})!
	item := MediaItem{
		name:      name
		path:      canon
		mime_type: entry.mime_type
		size:      entry.size
		asset_url: entry.url
	}
	s.items[name] = item
	return item
}

fn (mut s MultimediaStudioApp) grant_and_register_all() ! {
	for name in s.scoped.list('')! {
		if name.starts_with('.') {
			continue
		}
		st := s.scoped.stat(name) or { continue }
		if st.is_file {
			_ := s.grant_and_register_file(name)!
		}
	}
}

fn (mut s MultimediaStudioApp) register_cmd(command string, handler ipc.Handler) ! {
	s.router.register(command, handler)
	s.app.register_command_handler(command, fn [handler, command] (arg string) !string {
		return handler(ipc.new_message('app', command, arg))
	})!
	if s.wb != unsafe { nil } {
		s.wb.grant_capability(capabilities.Capability{
			window:  studio_window
			command: command
			scopes:  [studio_origin]
		})
		s.wb.register_command(command, handler)
	}
}

fn (mut s MultimediaStudioApp) register_commands() ! {
	mut st := s
	for adapter_cmd in [
		adapters.command_asset_register,
		adapters.command_asset_revoke,
		adapters.command_grant_check,
		adapters.command_grant_list,
		adapters.command_grant_revoke,
		adapters.command_fs_export_file,
		adapters.command_window_maximize,
		adapters.command_window_unmaximize,
		adapters.command_window_set_fullscreen,
		adapters.command_window_available_monitors,
	] {
		c := adapter_cmd
		s.app.register_command_handler(c, fn [st, c] (arg string) !string {
			return st.router.dispatch(ipc.new_message('app', c, arg))
		})!
		if s.wb != unsafe { nil } {
			s.wb.grant_capability(capabilities.Capability{
				window:  studio_window
				command: c
				scopes:  [studio_origin]
			})
			s.wb.register_command(c, fn [st] (msg ipc.Message) !string {
				return st.router.dispatch(msg)
			})
		}
	}

	s.register_cmd(command_studio_list_media, fn [mut st] (_msg ipc.Message) !string {
		mut list := []MediaItem{cap: st.items.len}
		mut names := st.items.keys()
		names.sort()
		for n in names {
			list << st.items[n]
		}
		return json2.encode(list)
	})!

	s.register_cmd(command_studio_seek_range, fn [mut st] (msg ipc.Message) !string {
		inp := json2.decode[RangeProbeInput](msg.payload) or {
			return error('studio: invalid RangeProbeInput: ${err.msg()}')
		}
		item := st.items[inp.name] or {
			return error('studio: unknown media item "${inp.name}"')
		}
		resp := st.proto.resolve_request(webview.ProtocolRequest{
			uri:    item.asset_url
			method: 'GET'
			range:  inp.range
		})!
		mut preview_bytes := []u8{}
		if resp.file_path != '' && (resp.status == 200 || resp.status == 206) {
			preview_bytes = webview.read_protocol_file_slice(resp.file_path, resp.range_start,
				resp.range_end)!
		}
		return json2.encode(RangeProbeResult{
			url:           item.asset_url
			status:        resp.status
			mime_type:     resp.mime_type
			content_range: resp.headers['Content-Range'] or { '' }
			slice_len:     preview_bytes.len
			preview_hex:   preview_bytes.hex()
		})
	})!

	s.register_cmd(command_studio_export_media, fn [mut st] (msg ipc.Message) !string {
		inp := json2.decode[MediaNameInput](msg.payload) or {
			return error('studio: invalid MediaNameInput: ${err.msg()}')
		}
		clean := fs.clean_relative(inp.name)!
		dst := os.join_path(st.export_dir, clean)
		return st.scoped.export_file(clean, dst, fs.ExportOptions{
			overwrite: true
		})!
	})!

	s.register_cmd(command_studio_grant_media, fn [mut st] (msg ipc.Message) !string {
		inp := json2.decode[MediaNameInput](msg.payload) or {
			return error('studio: invalid MediaNameInput: ${err.msg()}')
		}
		item := st.grant_and_register_file(inp.name)!
		return json2.encode(item)
	})!

	s.register_cmd(command_studio_revoke_media, fn [mut st] (msg ipc.Message) !string {
		inp := json2.decode[MediaNameInput](msg.payload) or {
			return error('studio: invalid MediaNameInput: ${err.msg()}')
		}
		item := st.items[inp.name] or {
			return error('studio: unknown media item "${inp.name}"')
		}
		_ := st.assets.revoke(item.asset_url)
		_ := st.grants.revoke(item.path)
		st.items[inp.name] = MediaItem{
			...item
			asset_url: ''
		}
		return 'revoked'
	})!

	s.register_cmd(command_studio_window_telemetry, fn [mut st] (_msg ipc.Message) !string {
		mut state_name := '${st.app.state}'
		mut width := st.app.config.width
		mut height := st.app.config.height
		mut monitor_name := 'headless'
		mut gdk := 'mock'
		if st.wb != unsafe { nil } && st.app.window_id > 0 {
			if ws := st.wb.window_state(st.app.window_id) {
				state_name = '${ws.state}'
				width = ws.config.width
				height = ws.config.height
			}
			gdk = st.wb.gdk_backend(st.app.window_id)
			if mon := st.wb.primary_monitor(st.app.window_id) {
				monitor_name = '${mon.name} (${mon.width}x${mon.height})'
			}
		} else {
			mut pure_win := window.new_window(window.WindowConfig{
				title:  st.app.config.title
				width:  width
				height: height
			})!
			pure_win.show()!
			state_name = '${pure_win.state}'
		}
		return json2.encode(WindowTelemetryPayload{
			window_state: state_name
			width:        width
			height:       height
			resizable:    true
			drag_drop:    true
			monitor_name: monitor_name
			gdk_backend:  gdk
			resource_dir: st.paths_res.resource_dir()
		})
	})!
}
