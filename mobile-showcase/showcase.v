// Core showcase state, P0 mobile plugins (`haptics`, `share`, `biometrics`),
// runtime OS permissions, status bar, `asset://` HTTP 206 range media, and
// `BinaryStore` (`vulpi://ipc-bin/`) wiring for `mobile-showcase`.
module main

import math
import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.plugins.biometrics
import vulpi.plugins.connectivity
import vulpi.plugins.fs
import vulpi.plugins.hosts
import vulpi.plugins.log
import vulpi.plugins.osinfo
import vulpi.plugins.power
import vulpi.plugins.share
import vulpi.runtime
import vulpi.webview
import x.json2

pub const showcase_window = 'main'
pub const showcase_origin = 'vulpi://app'
pub const command_showcase_range_probe = 'showcase.range_probe'
pub const command_showcase_binary_roundtrip = 'showcase.binary_roundtrip'
pub const command_showcase_summary = 'showcase.summary'

// ShowcaseConfig configures the data directory and manifest JSON.
pub struct ShowcaseConfig {
pub:
	data_dir      string
	manifest_json string
}

// RangeProbeInput requests a byte range slice on the bundled chime audio asset.
pub struct RangeProbeInput {
pub:
	range string = 'bytes=0-15'
}

// RangeProbeResult describes an HTTP 200/206 `asset://` media range response.
pub struct RangeProbeResult {
pub:
	url           string
	status        int
	mime_type     string
	content_range string
	slice_len     int
	preview_hex   string
}

// BinaryRoundtripInput configures a `vulpi://ipc-bin/` transfer check.
pub struct BinaryRoundtripInput {
pub:
	label string = 'mobile-showcase'
}

// BinaryRoundtripResult verifies zero-copy `BinaryStore` storage and retrieval.
pub struct BinaryRoundtripResult {
pub:
	uri        string
	mime_type  string
	byte_len   int
	matches    bool
	total_used int
}

// ShowcaseSummary aggregates device telemetry and mobile plugin readiness.
pub struct ShowcaseSummary {
pub:
	os_name          string
	arch             string
	battery_percent  f64
	online           bool
	can_share        bool
	biometrics_avail bool
	biometry_type    string
	chime_asset_url  string
}

struct MockShowcaseSnapshotHost {}

fn (mut h MockShowcaseSnapshotHost) capture_snapshot(_window_id int, inp hosts.SnapshotInput) !hosts.SnapshotPayload {
	_ = h
	fmt := if inp.format.trim_space().to_lower() in ['jpeg', 'jpg'] {
		'jpeg'
	} else {
		'png'
	}
	mime := if fmt == 'jpeg' { 'image/jpeg' } else { 'image/png' }
	return hosts.SnapshotPayload{
		format:    fmt
		mime_type: mime
		bytes_len: 8
		data_b64:  'iVBORw0KGgo='
	}
}

struct MockShowcaseMobileHost {
	perms capabilities.PermissionSet
mut:
	last_status_bar hosts.MobileStatusBarInput
}

fn (mut h MockShowcaseMobileHost) set_status_bar(inp hosts.MobileStatusBarInput) ! {
	wv_style := webview.parse_status_bar_style(inp.style)!
	webview.validate_status_bar_config(webview.StatusBarConfig{
		style:      wv_style
		background: inp.background
		overlay:    inp.overlay
		visible:    inp.visible
	})!
	h.last_status_bar = inp
}

fn (mut h MockShowcaseMobileHost) check_os_permission(kind_raw string) !hosts.MobilePermissionStatus {
	kind := webview.parse_permission_kind(kind_raw)!
	st := webview.check_os_permission(h.perms, showcase_window, kind, showcase_origin)
	return hosts.MobilePermissionStatus{
		permission:    st.permission
		state:         webview.permission_state_name(st.state)
		granted:       st.granted
		can_ask_again: st.can_ask_again
		reason:        st.reason
	}
}

fn (mut h MockShowcaseMobileHost) request_os_permission(kind_raw string) !hosts.MobilePermissionStatus {
	kind := webview.parse_permission_kind(kind_raw)!
	st := webview.request_os_permission(h.perms, showcase_window, kind, showcase_origin)
	return hosts.MobilePermissionStatus{
		permission:    st.permission
		state:         webview.permission_state_name(st.state)
		granted:       st.granted
		can_ask_again: st.can_ask_again
		reason:        st.reason
	}
}

// ShowcaseApp bundles `runtime.App`, `ipc.Router`, `Adapters`, `AssetRegistry`,
// `GrantRegistry`, and `BinaryStore`.
@[heap]
pub struct ShowcaseApp {
pub mut:
	app          runtime.App
	router       ipc.Router
	perms        capabilities.PermissionSet
	scoped       fs.ScopedFs
	logger       log.Logger
	grants       &capabilities.GrantRegistry
	assets       &webview.AssetRegistry
	proto        &webview.ProtocolRegistry
	ads          adapters.Adapters
	binary_store &ipc.BinaryStore
	wb           &runtime.WebviewBackend = unsafe { nil }
	chime_url    string
}

// close is a lifecycle cleanup hook for ShowcaseApp.
pub fn (mut s ShowcaseApp) close() {
	_ = s
}

// showcase_granted_commands lists every capability explicitly granted to `mobile-showcase`.
pub fn showcase_granted_commands() []string {
	return [
		adapters.command_os_info,
		adapters.command_power_info,
		adapters.command_connectivity_info,
		adapters.command_permissions_check,
		adapters.command_permissions_request,
		adapters.command_haptics_impact,
		adapters.command_haptics_notification,
		adapters.command_haptics_selection,
		adapters.command_haptics_vibrate,
		adapters.command_share_can_share,
		adapters.command_share_share,
		adapters.command_biometrics_is_available,
		adapters.command_biometrics_authenticate,
		adapters.command_geolocation_get_current_position,
		adapters.command_geolocation_watch_position,
		adapters.command_geolocation_clear_watch,
		adapters.command_keyboard_show,
		adapters.command_keyboard_hide,
		adapters.command_keyboard_set_resize_mode,
		adapters.command_camera_capture_photo,
		adapters.command_camera_pick_image,
		adapters.command_camera_scan_barcode,
		adapters.command_window_set_status_bar,
		adapters.command_webview_capture_snapshot,
		'webview.permission.camera',
		'webview.permission.geolocation',
		'webview.permission.notifications',
		'webview.permission.photos',
		'webview.permission.biometrics',
		adapters.command_asset_register,
		adapters.command_grant_check,
		command_showcase_range_probe,
		command_showcase_binary_roundtrip,
		command_showcase_summary,
	]
}

// showcase_default_permissions builds the deny-by-default capability set for `mobile-showcase`.
pub fn showcase_default_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for cmd in showcase_granted_commands() {
		perms.grant(capabilities.Capability{
			window:  showcase_window
			command: cmd
			scopes:  [showcase_origin]
		})
	}
	return perms
}

fn generate_chime_wav() []u8 {
	sample_rate := 8000
	samples := 800
	data_len := samples * 2
	total_len := 44 + data_len
	mut buf := []u8{len: total_len}
	buf[0] = `R`
	buf[1] = `I`
	buf[2] = `F`
	buf[3] = `F`
	riff_size := u32(total_len - 8)
	buf[4] = u8(riff_size & 0xff)
	buf[5] = u8((riff_size >> 8) & 0xff)
	buf[6] = u8((riff_size >> 16) & 0xff)
	buf[7] = u8((riff_size >> 24) & 0xff)
	buf[8] = `W`
	buf[9] = `A`
	buf[10] = `V`
	buf[11] = `E`
	buf[12] = `f`
	buf[13] = `m`
	buf[14] = `t`
	buf[15] = ` `
	buf[16] = 16
	buf[20] = 1
	buf[22] = 1
	buf[24] = u8(sample_rate & 0xff)
	buf[25] = u8((sample_rate >> 8) & 0xff)
	byte_rate := u32(sample_rate * 2)
	buf[28] = u8(byte_rate & 0xff)
	buf[29] = u8((byte_rate >> 8) & 0xff)
	buf[32] = 2
	buf[34] = 16
	buf[36] = `d`
	buf[37] = `a`
	buf[38] = `t`
	buf[39] = `a`
	buf[40] = u8(data_len & 0xff)
	buf[41] = u8((data_len >> 8) & 0xff)
	buf[42] = u8((data_len >> 16) & 0xff)
	buf[43] = u8((data_len >> 24) & 0xff)
	for i in 0 .. samples {
		t := f64(i) / f64(sample_rate)
		v := int(math.sin(2.0 * math.pi * 523.25 * t) * 8000.0)
		s := i16(v)
		idx := 44 + i * 2
		buf[idx] = u8(s & 0xff)
		buf[idx + 1] = u8((u16(s) >> 8) & 0xff)
	}
	return buf
}

// build_app constructs `ShowcaseApp` over `backend` (`WebviewBackend` in `main.v`,
// `MockBackend` in `main_test.v`).
pub fn build_app(backend runtime.Backend, cfg ShowcaseConfig) !&ShowcaseApp {
	os.mkdir_all(cfg.data_dir)!
	scoped := fs.new_scoped_fs(cfg.data_dir)!
	if !scoped.exists('chime.wav') {
		scoped.write_bytes_atomic('chime.wav', generate_chime_wav(), 0o600)!
	}

	mut perms := showcase_default_permissions()
	if cfg.manifest_json.trim_space() != '' {
		manifest := capabilities.load_manifest_json(cfg.manifest_json)!
		perms = manifest.to_permission_set()
	}

	app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Mobile Showcase'
		title:  'Vulpi Mobile Showcase'
		width:  420
		height: 840
	}, backend)!

	mut logger := log.new_logger(.info)
	mut router := ipc.new_router()
	mut grants := capabilities.new_grant_registry()
	mut assets := webview.new_asset_registry()
	assets.attach_grants(grants, true)
	mut proto := webview.new_protocol_registry()
	assets.install(mut proto, 'asset')!

	mut bstore := &ipc.BinaryStore{
		max_total_bytes: ipc.default_max_binary_bytes
	}
	ads := adapters.new_adapters(scoped, mut logger, perms, showcase_window, showcase_origin)
	ads.set_grants(mut grants)
	ads.set_binary_store(mut bstore)
	ads.set_mobile_host(MockShowcaseMobileHost{
		perms: perms
	})
	ads.set_snapshot_host(MockShowcaseSnapshotHost{})
	adapters.register_osinfo(mut router, ads)
	adapters.register_power(mut router, ads)
	adapters.register_connectivity(mut router, ads)
	adapters.register_window(mut router, ads)
	adapters.register_mobile_plugins(mut router, ads)
	adapters.register_fs(mut router, ads)

	mut showcase := &ShowcaseApp{
		app:          app
		router:       router
		perms:        perms
		scoped:       scoped
		logger:       logger
		grants:       grants
		assets:       assets
		proto:        proto
		ads:          ads
		binary_store: bstore
	}

	mut b := backend
	if mut b is runtime.WebviewBackend {
		showcase.wb = b
		b.bind_window_adapters(ads)
		adapters.register_osinfo(mut b.router(), ads)
		adapters.register_power(mut b.router(), ads)
		adapters.register_connectivity(mut b.router(), ads)
		adapters.register_window(mut b.router(), ads)
		adapters.register_mobile_plugins(mut b.router(), ads)
		showcase.grants = ads.grants()
		showcase.assets.attach_grants(showcase.grants, true)
		showcase.assets.install(mut webview.default_protocol_registry(), 'asset')!
		showcase.binary_store = b.binary_store()
	}

	chime_canon := scoped.canonical_path('chime.wav')!
	_ := showcase.grants.grant(capabilities.GrantRequest{
		path:       chime_canon
		mode:       .read
		webview_id: showcase_window
	})!
	entry := showcase.assets.register_asset(webview.RegisterAssetOptions{
		path:       chime_canon
		webview_id: showcase_window
	})!
	showcase.chime_url = entry.url

	showcase.register_commands()!
	return showcase
}

fn (mut s ShowcaseApp) register_cmd(command string, handler ipc.Handler) ! {
	s.router.register(command, handler)
	s.app.register_command_handler(command, fn [handler, command] (arg string) !string {
		return handler(ipc.new_message('app', command, arg))
	})!
	if s.wb != unsafe { nil } {
		s.wb.grant_capability(capabilities.Capability{
			window:  showcase_window
			command: command
			scopes:  [showcase_origin]
		})
		s.wb.register_command(command, handler)
	}
}

fn (mut s ShowcaseApp) register_commands() ! {
	mut st := s
	for adapter_cmd in [
		adapters.command_os_info,
		adapters.command_power_info,
		adapters.command_connectivity_info,
		adapters.command_permissions_check,
		adapters.command_permissions_request,
		adapters.command_haptics_impact,
		adapters.command_haptics_notification,
		adapters.command_haptics_selection,
		adapters.command_haptics_vibrate,
		adapters.command_share_can_share,
		adapters.command_share_share,
		adapters.command_biometrics_is_available,
		adapters.command_biometrics_authenticate,
		adapters.command_geolocation_get_current_position,
		adapters.command_geolocation_watch_position,
		adapters.command_geolocation_clear_watch,
		adapters.command_keyboard_show,
		adapters.command_keyboard_hide,
		adapters.command_keyboard_set_resize_mode,
		adapters.command_camera_capture_photo,
		adapters.command_camera_pick_image,
		adapters.command_camera_scan_barcode,
		adapters.command_window_set_status_bar,
		adapters.command_webview_capture_snapshot,
	] {
		c := adapter_cmd
		s.app.register_command_handler(c, fn [st, c] (arg string) !string {
			return st.router.dispatch(ipc.new_message('app', c, arg))
		})!
	}

	s.register_cmd(command_showcase_range_probe, fn [mut st] (msg ipc.Message) !string {
		if !st.perms.check(command_showcase_range_probe, showcase_window, showcase_origin) {
			return error('capabilities: command "${command_showcase_range_probe}" denied')
		}
		mut rng := 'bytes=0-15'
		if msg.payload.trim_space().starts_with('{') {
			inp := json2.decode[RangeProbeInput](msg.payload) or {
				return error('showcase: invalid RangeProbeInput: ${err.msg()}')
			}
			if inp.range.trim_space() != '' {
				rng = inp.range.trim_space()
			}
		}
		resp := st.proto.resolve_request(webview.ProtocolRequest{
			uri:    st.chime_url
			method: 'GET'
			range:  rng
		})!
		mut preview := []u8{}
		if resp.file_path != '' && (resp.status == 200 || resp.status == 206) {
			preview = webview.read_protocol_file_slice(resp.file_path, resp.range_start,
				resp.range_end)!
		}
		return json2.encode(RangeProbeResult{
			url:           st.chime_url
			status:        resp.status
			mime_type:     resp.mime_type
			content_range: resp.headers['Content-Range'] or { '' }
			slice_len:     preview.len
			preview_hex:   preview.hex()
		})
	})!

	s.register_cmd(command_showcase_binary_roundtrip, fn [mut st] (msg ipc.Message) !string {
		if !st.perms.check(command_showcase_binary_roundtrip, showcase_window, showcase_origin) {
			return error('capabilities: command "${command_showcase_binary_roundtrip}" denied')
		}
		mut label := 'mobile-showcase'
		if msg.payload.trim_space().starts_with('{') {
			inp := json2.decode[BinaryRoundtripInput](msg.payload) or {
				return error('showcase: invalid BinaryRoundtripInput: ${err.msg()}')
			}
			if inp.label.trim_space() != '' {
				label = inp.label.trim_space()
			}
		}
		raw := 'vulpi-bin:${label}:0.18.0'.bytes()
		payload := ipc.BinaryPayload{
			id:        'showcase-${label}'
			mime_type: 'application/octet-stream'
			data:      raw
		}
		uri := if st.wb != unsafe { nil } {
			st.wb.put_binary(payload)!
		} else {
			st.binary_store.put(payload)!
		}
		got := st.binary_store.get(payload.id)!
		return json2.encode(BinaryRoundtripResult{
			uri:        uri
			mime_type:  got.mime_type
			byte_len:   got.data.len
			matches:    got.data == raw
			total_used: st.binary_store.total_bytes_used()
		})
	})!

	s.register_cmd(command_showcase_summary, fn [mut st] (_msg ipc.Message) !string {
		if !st.perms.check(command_showcase_summary, showcase_window, showcase_origin) {
			return error('capabilities: command "${command_showcase_summary}" denied')
		}
		host := osinfo.info()
		pwr := power.info()
		conn := connectivity.info()
		bio := biometrics.is_available()
		return json2.encode(ShowcaseSummary{
			os_name:          host.os_name
			arch:             host.arch
			battery_percent:  pwr.battery_percent
			online:           conn.online
			can_share:        share.can_share()
			biometrics_avail: bio.available
			biometry_type:    bio.biometry_type
			chime_asset_url:  st.chime_url
		})
	})!
}
