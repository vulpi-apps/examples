// Core streaming HTTP/SSE workbench, deterministic loopback fixture server,
// `ipc.Channel` streaming + cancellation, atomic `0600` disk downloads,
// `vulpi://ipc-bin/` binary IPC, and `opener`/`idle` integration for
// Reference App C (`streaming-workbench`).
module main

import net
import os
import time
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.plugins.fs
import vulpi.plugins.http
import vulpi.plugins.idle
import vulpi.plugins.log
import vulpi.plugins.opener
import vulpi.runtime
import x.json2

pub const wb_window = 'main'
pub const wb_origin = 'vulpi://app'

pub const command_bench_stream_sse = 'bench.stream_sse'
pub const command_bench_cancel_stream = 'bench.cancel_stream'
pub const command_bench_download_atomic = 'bench.download_atomic'
pub const command_bench_binary_ipc = 'bench.binary_ipc'
pub const command_bench_system_signals = 'bench.system_signals'

// WorkbenchConfig configures the download directory and fixture server.
pub struct WorkbenchConfig {
pub:
	downloads_dir string
	manifest_json string
}

// StreamSseInput configures an SSE stream request against the local fixture.
pub struct StreamSseInput {
pub:
	channel_id string = 'sse-channel'
	path       string = '/sse'
}

// StreamSseSummary summarizes frames received and credit window status.
pub struct StreamSseSummary {
pub:
	channel_id  string
	chunk_count int
	total_bytes u64
	status_code int
}

// DownloadArtifactInput configures an atomic disk download test.
pub struct DownloadArtifactInput {
pub:
	filename  string = 'artifact.bin'
	endpoint  string = '/artifact.bin'
	max_bytes u64    = 65536
}

// BinaryIpcSummary summarizes a staged `vulpi://ipc-bin/` payload.
pub struct BinaryIpcSummary {
pub:
	uri        string
	bytes_len  int
	mime_type  string
	store_size int
}

// SystemSignalsSummary reports `opener` policy validation and `idle.user_idle_ms`.
pub struct SystemSignalsSummary {
pub:
	opener_https_valid bool
	opener_js_rejected bool
	user_idle_json     string
	active_streams     int
}

// LoopbackFixtureServer is an offline deterministic HTTP/SSE server on 127.0.0.1.
@[heap]
pub struct LoopbackFixtureServer {
pub mut:
	listener &net.TcpListener = unsafe { nil }
	port     int
	stopped  bool
}

// start_fixture_server binds `127.0.0.1:0` and serves deterministic SSE,
// slow chunked (cancellable), binary artifact, and wrong-MIME responses.
pub fn start_fixture_server() !&LoopbackFixtureServer {
	mut listener := net.listen_tcp(.ip, '127.0.0.1:0')!
	port := listener.addr()!.port()!
	mut srv := &LoopbackFixtureServer{
		listener: listener
		port:     port
	}
	spawn srv.serve_loop()
	return srv
}

fn (mut s LoopbackFixtureServer) serve_loop() {
	for !s.stopped {
		mut conn := s.listener.accept() or { break }
		mut req_buf := []u8{len: 2048}
		n := conn.read(mut req_buf) or { 0 }
		req := if n > 0 { req_buf[..n].bytestr() } else { '' }
		if req.contains('GET /sse') {
			conn.write_string('HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n') or {}
			conn.write_string('10\r\ndata: chunk-one\n\r\n') or {}
			time.sleep(10 * time.millisecond)
			conn.write_string('10\r\ndata: chunk-two\n\r\n') or {}
			conn.write_string('0\r\n\r\n') or {}
		} else if req.contains('GET /slow') {
			conn.write_string('HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n') or {}
			for _ in 0 .. 40 {
				conn.write_string('5\r\nhello\r\n') or { break }
				time.sleep(15 * time.millisecond)
			}
			conn.write_string('0\r\n\r\n') or {}
		} else if req.contains('GET /bad-mime') {
			conn.write_string('HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: 9\r\nConnection: close\r\n\r\n<h1>hi</h1>') or {}
		} else {
			payload := 'vulpi-binary-artifact'
			conn.write_string('HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: ${payload.len}\r\nConnection: close\r\n\r\n${payload}') or {}
		}
		conn.close() or {}
	}
}

// close stops the loopback fixture server cleanly.
pub fn (mut s LoopbackFixtureServer) close() {
	s.stopped = true
	if s.listener != unsafe { nil } {
		s.listener.close() or {}
	}
}

// WorkbenchApp bundles `runtime.App`, `HttpClient`, `StreamManager`,
// `BinaryStore`, `Opener`, `IdleDetector`, and the loopback fixture server.
@[heap]
pub struct WorkbenchApp {
pub mut:
	app          runtime.App
	router       ipc.Router
	perms        capabilities.PermissionSet
	scoped       fs.ScopedFs
	logger       log.Logger
	client       http.HttpClient
	stream_mgr   &http.StreamManager
	binary_store &ipc.BinaryStore
	ads          adapters.Adapters
	fixture      &LoopbackFixtureServer  = unsafe { nil }
	wb           &runtime.WebviewBackend = unsafe { nil }
}

// close releases the loopback fixture server and adapter background state.
pub fn (mut w WorkbenchApp) close() {
	w.ads.close_resources()
	if w.fixture != unsafe { nil } {
		w.fixture.close()
	}
}

// workbench_default_permissions returns the deny-by-default capability set.
pub fn workbench_default_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for cmd in [
		command_bench_stream_sse,
		command_bench_cancel_stream,
		command_bench_download_atomic,
		command_bench_binary_ipc,
		command_bench_system_signals,
		adapters.command_http_stream,
		adapters.command_http_cancel,
		adapters.command_http_download,
		adapters.command_opener_open_url,
		adapters.command_opener_open_path,
		adapters.command_opener_reveal_in_dir,
		adapters.command_idle_user_idle_ms,
	] {
		perms.grant(capabilities.Capability{
			window:  wb_window
			command: cmd
			scopes:  [wb_origin]
		})
	}
	return perms
}

// build_app constructs `WorkbenchApp` over `backend` (`WebviewBackend` in
// `main.v` and `MockBackend` in `main_test.v`).
pub fn build_app(backend runtime.Backend, cfg WorkbenchConfig) !&WorkbenchApp {
	os.mkdir_all(cfg.downloads_dir)!
	scoped := fs.new_scoped_fs(cfg.downloads_dir)!

	mut perms := workbench_default_permissions()
	if cfg.manifest_json.trim_space() != '' {
		manifest := capabilities.load_manifest_json(cfg.manifest_json)!
		perms = manifest.to_permission_set()
	}

	app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Streaming Workbench'
		title:  'Vulpi Streaming Workbench'
		width:  1160
		height: 760
	}, backend)!

	fixture := start_fixture_server()!
	mut logger := log.new_logger(.info)
	client := http.HttpClient{
		allowed_hosts: ['127.0.0.1']
		timeout_ms:    5000
	}
	mut router := ipc.new_router()
	ads := adapters.new_adapters_with_http(scoped, client, mut logger, perms, wb_window,
		wb_origin)
	ads.set_idle_query(fn () ?u64 {
		return u64(250)
	})
	ads.set_opener_dispatch(fn (_action opener.OpenerAction, _target string, _open_with string) ! {})
	ads.register(mut router)

	mut wb_app := &WorkbenchApp{
		app:          app
		router:       router
		perms:        perms
		scoped:       scoped
		logger:       logger
		client:       client
		stream_mgr:   http.new_stream_manager()
		binary_store: &ipc.BinaryStore{
			max_total_bytes: ipc.default_max_binary_bytes
		}
		ads:          ads
		fixture:      fixture
	}

	mut b := backend
	if mut b is runtime.WebviewBackend {
		wb_app.wb = b
		b.bind_window_adapters(ads)
		mut self_ref := wb_app
		b.on_cleanup(fn [mut self_ref] () {
			self_ref.close()
		})
	}

	wb_app.register_commands()!
	return wb_app
}

fn (mut w WorkbenchApp) register_cmd(command string, handler ipc.Handler) ! {
	w.router.register(command, handler)
	w.app.register_command_handler(command, fn [handler, command] (arg string) !string {
		return handler(ipc.new_message('app', command, arg))
	})!
	if w.wb != unsafe { nil } {
		w.wb.grant_capability(capabilities.Capability{
			window:  wb_window
			command: command
			scopes:  [wb_origin]
		})
		w.wb.register_command(command, handler)
	}
}

fn (mut w WorkbenchApp) emit_channel_event(channel_id string, kind ipc.ChannelEventKind, payload string) {
	if w.wb != unsafe { nil } && w.app.window_id > 0 {
		w.wb.emit_channel(w.app.window_id, channel_id, kind, payload) or {}
	}
}

fn (mut w WorkbenchApp) register_commands() ! {
	mut st := w
	for adapter_cmd in [
		adapters.command_http_stream,
		adapters.command_http_cancel,
		adapters.command_http_download,
		adapters.command_opener_open_url,
		adapters.command_opener_open_path,
		adapters.command_opener_reveal_in_dir,
		adapters.command_idle_user_idle_ms,
	] {
		c := adapter_cmd
		w.app.register_command_handler(c, fn [st, c] (arg string) !string {
			return st.router.dispatch(ipc.new_message('app', c, arg))
		})!
		if w.wb != unsafe { nil } {
			w.wb.grant_capability(capabilities.Capability{
				window:  wb_window
				command: c
				scopes:  [wb_origin]
			})
			w.wb.register_command(c, fn [st] (msg ipc.Message) !string {
				return st.router.dispatch(msg)
			})
		}
	}

	w.register_cmd(command_bench_stream_sse, fn [mut st] (msg ipc.Message) !string {
		mut inp := StreamSseInput{}
		if msg.payload.trim_space().starts_with('{') {
			inp = json2.decode[StreamSseInput](msg.payload) or {
				return error('bench: invalid StreamSseInput: ${err.msg()}')
			}
		}
		mut ch_ref := st.router.open_channel(inp.channel_id, 4)!
		mut chunk_count := 0
		mut total_bytes := u64(0)
		mut status_code := 0
		chunk_ptr := &chunk_count
		bytes_ptr := &total_bytes
		status_ptr := &status_code

		st.client.stream(mut st.stream_mgr, 'sse-${inp.channel_id}', http.RequestOptions{
			method: .get
			url:    'http://127.0.0.1:${st.fixture.port}${inp.path}'
		}, fn [mut st, mut ch_ref, chunk_ptr, bytes_ptr, status_ptr, inp] (ev http.HttpStreamEvent) {
			match ev.kind {
				.headers {
					unsafe {
						*status_ptr = ev.status_code
					}
				}
				.chunk {
					if ch_ref.available_credits() <= 0 {
						ch_ref.ack_credits(4) or {}
					}
					frame := ch_ref.send_data(ev.chunk.bytestr()) or { return }
					st.emit_channel_event(inp.channel_id, .data, ipc.encode_channel_frame(frame))
					unsafe {
						*chunk_ptr += 1
						*bytes_ptr += u64(ev.chunk.len)
					}
				}
				.done {
					unsafe {
						*bytes_ptr = ev.total_bytes
					}
				}
				.error {}
			}
		})!

		end_frame := st.router.close_channel(inp.channel_id)!
		st.emit_channel_event(inp.channel_id, .end, ipc.encode_channel_frame(end_frame))
		return json2.encode(StreamSseSummary{
			channel_id:  inp.channel_id
			chunk_count: chunk_count
			total_bytes: total_bytes
			status_code: status_code
		})
	})!

	w.register_cmd(command_bench_cancel_stream, fn [mut st] (_msg ipc.Message) !string {
		mut got_cancel := false
		cancel_ptr := &got_cancel
		st.client.stream(mut st.stream_mgr, 'cancel-probe', http.RequestOptions{
			method: .get
			url:    'http://127.0.0.1:${st.fixture.port}/slow'
		}, fn [mut st, cancel_ptr] (ev http.HttpStreamEvent) {
			if ev.kind == .chunk {
				_ := st.stream_mgr.cancel('cancel-probe')
			}
			if ev.kind == .error && ev.code == 'cancelled' {
				unsafe {
					*cancel_ptr = true
				}
			}
		}) or {
			if got_cancel {
				return 'cancelled'
			}
			return err
		}
		return if got_cancel { 'cancelled' } else { 'completed' }
	})!

	w.register_cmd(command_bench_download_atomic, fn [mut st] (msg ipc.Message) !string {
		mut inp := DownloadArtifactInput{}
		if msg.payload.trim_space().starts_with('{') {
			inp = json2.decode[DownloadArtifactInput](msg.payload) or {
				return error('bench: invalid DownloadArtifactInput: ${err.msg()}')
			}
		}
		res := st.client.download(http.DownloadOptions{
			url:           'http://127.0.0.1:${st.fixture.port}${inp.endpoint}'
			max_bytes:     inp.max_bytes
			content_types: ['application/octet-stream']
		}, st.scoped, inp.filename, none)!
		return json2.encode(res)
	})!

	w.register_cmd(command_bench_binary_ipc, fn [mut st] (_msg ipc.Message) !string {
		payload := ipc.BinaryPayload{
			id:        'bench-bin-1'
			mime_type: 'application/octet-stream'
			data:      [u8(0xde), 0xad, 0xbe, 0xef, 0x01, 0x02]
		}
		uri := if st.wb != unsafe { nil } {
			st.wb.put_binary(payload)!
		} else {
			st.binary_store.put(payload)!
		}
		return json2.encode(BinaryIpcSummary{
			uri:        uri
			bytes_len:  payload.data.len
			mime_type:  payload.mime_type
			store_size: if st.wb != unsafe { nil } {
				payload.data.len
			} else {
				int(st.binary_store.total_bytes_used())
			}
		})
	})!

	w.register_cmd(command_bench_system_signals, fn [mut st] (_msg ipc.Message) !string {
		mut https_ok := false
		if _ := opener.validate_external_url('https://vulpi-apps.github.io/') {
			https_ok = true
		}
		mut js_rejected := false
		opener.validate_external_url('javascript:alert(1)') or { js_rejected = true }
		det := idle.IdleDetector{
			query: fn () ?u64 {
				return u64(250)
			}
		}
		return json2.encode(SystemSignalsSummary{
			opener_https_valid: https_ok
			opener_js_rejected: js_rejected
			user_idle_json:     det.user_idle_json()
			active_streams:     st.stream_mgr.active_count()
		})
	})!
}
