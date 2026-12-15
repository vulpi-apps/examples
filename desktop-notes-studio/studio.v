// Core application state, typed IPC commands, streaming export channel,
// plugin wiring, and native desktop configuration for Desktop Notes Studio.
module main

import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.fs
import vulpi.plugins.log
import vulpi.plugins.osinfo
import vulpi.plugins.process_info
import vulpi.plugins.storage
import vulpi.runtime
import vulpi.webview
import x.json2

pub const studio_window = 'main'
pub const studio_origin = 'vulpi://app'
pub const command_studio_list_notes = 'studio.list_notes'
pub const command_studio_read_note = 'studio.read_note'
pub const command_studio_save_note = 'studio.save_note'
pub const command_studio_delete_note = 'studio.delete_note'
pub const command_studio_stream_export = 'studio.stream_export'
pub const command_studio_system_info = 'studio.system_info'
pub const command_studio_pref_get = 'studio.pref_get'
pub const command_studio_pref_set = 'studio.pref_set'
pub const command_studio_context_menu = 'studio.context_menu'

// StudioConfig configures the Desktop Notes Studio workspace and storage.
pub struct StudioConfig {
pub:
	// workspace_dir is the directory where Markdown notes are persisted.
	workspace_dir string
	// storage_dir is the directory where key-value preferences are persisted.
	storage_dir string
	// manifest_json is the embedded `vulpi.config.json` capability manifest.
	manifest_json string
}

// NoteNameInput is the typed JSON input for `studio.read_note` and `studio.delete_note`.
pub struct NoteNameInput {
pub:
	name string
}

// SaveNoteInput is the typed JSON input for `studio.save_note`.
pub struct SaveNoteInput {
pub:
	name    string
	content string
}

// StreamExportInput is the typed JSON input for `studio.stream_export`.
pub struct StreamExportInput {
pub:
	channel_id string = 'studio-export'
}

// PrefGetInput is the typed JSON input for `studio.pref_get`.
pub struct PrefGetInput {
pub:
	key string
}

// PrefSetInput is the typed JSON input for `studio.pref_set`.
pub struct PrefSetInput {
pub:
	key   string
	value string
}

// SystemTelemetry is the typed JSON payload returned by `studio.system_info`.
pub struct SystemTelemetry {
pub:
	os_name      string
	arch         string
	cpu_cores    int
	pid          int
	rss_bytes    u64
	uptime_ms    i64
	notes_root   string
	storage_root string
}

// StreamExportSummary describes a completed streaming + binary export.
pub struct StreamExportSummary {
pub:
	channel_id  string
	note_count  int
	total_bytes int
	binary_uri  string
}

// StudioApp bundles the runtime `App`, scoped plugins, capability
// policy, typed IPC router, and structured logger.
@[heap]
pub struct StudioApp {
pub mut:
	app          runtime.App
	router       ipc.Router
	perms        capabilities.PermissionSet
	scoped       fs.ScopedFs
	store        storage.Store
	logger       log.Logger
	tracker      process_info.Tracker
	binary_store &ipc.BinaryStore
	wb           &runtime.WebviewBackend = unsafe { nil }
}

// studio_command_specs returns canonical `ipc.CommandSpec` descriptors
// for TypeScript and JSON Schema codegen.
pub fn studio_command_specs() []ipc.CommandSpec {
	return [
		ipc.CommandSpec{
			command:        command_studio_list_notes
			description:    'List Markdown notes in the scoped workspace.'
			capability:     command_studio_list_notes
			payload_format: 'empty'
			output_kind:    .array_type
		},
		ipc.CommandSpec{
			command:         command_studio_read_note
			description:     'Read a single Markdown note from the scoped workspace.'
			capability:      command_studio_read_note
			payload_format:  'json'
			input_type_name: 'NoteNameInput'
			input_fields:    [
				ipc.FieldSpec{
					name: 'name'
					kind: .string_type
				},
			]
			output_kind:     .string_type
		},
		ipc.CommandSpec{
			command:         command_studio_save_note
			description:     'Save a Markdown note into the scoped workspace.'
			capability:      command_studio_save_note
			payload_format:  'json'
			input_type_name: 'SaveNoteInput'
			input_fields:    [
				ipc.FieldSpec{
					name: 'name'
					kind: .string_type
				},
				ipc.FieldSpec{
					name: 'content'
					kind: .string_type
				},
			]
			output_kind:     .string_type
		},
		ipc.CommandSpec{
			command:         command_studio_delete_note
			description:     'Delete a Markdown note from the scoped workspace.'
			capability:      command_studio_delete_note
			payload_format:  'json'
			input_type_name: 'NoteNameInput'
			input_fields:    [
				ipc.FieldSpec{
					name: 'name'
					kind: .string_type
				},
			]
			output_kind:     .string_type
		},
		ipc.CommandSpec{
			command:          command_studio_stream_export
			description:      'Stream all workspace notes over ipc.Channel and publish a binary bundle.'
			capability:       command_studio_stream_export
			payload_format:   'json'
			streaming:        true
			input_type_name:  'StreamExportInput'
			input_fields:     [
				ipc.FieldSpec{
					name:     'channel_id'
					kind:     .string_type
					required: false
				},
			]
			output_type_name: 'StreamExportSummary'
			output_fields:    [
				ipc.FieldSpec{
					name: 'channel_id'
					kind: .string_type
				},
				ipc.FieldSpec{
					name: 'note_count'
					kind: .int_type
				},
				ipc.FieldSpec{
					name: 'total_bytes'
					kind: .int_type
				},
				ipc.FieldSpec{
					name: 'binary_uri'
					kind: .string_type
				},
			]
		},
		ipc.CommandSpec{
			command:          command_studio_system_info
			description:      'Query host OS, CPU, and current process telemetry.'
			capability:       command_studio_system_info
			payload_format:   'empty'
			output_type_name: 'SystemTelemetry'
			output_fields:    [
				ipc.FieldSpec{
					name: 'os_name'
					kind: .string_type
				},
				ipc.FieldSpec{
					name: 'arch'
					kind: .string_type
				},
				ipc.FieldSpec{
					name: 'cpu_cores'
					kind: .int_type
				},
				ipc.FieldSpec{
					name: 'pid'
					kind: .int_type
				},
				ipc.FieldSpec{
					name: 'rss_bytes'
					kind: .int_type
				},
				ipc.FieldSpec{
					name: 'uptime_ms'
					kind: .int_type
				},
				ipc.FieldSpec{
					name: 'notes_root'
					kind: .string_type
				},
				ipc.FieldSpec{
					name: 'storage_root'
					kind: .string_type
				},
			]
		},
		ipc.CommandSpec{
			command:         command_studio_pref_get
			description:     'Read a studio preference from vulpi.plugins.storage.'
			capability:      command_studio_pref_get
			payload_format:  'json'
			input_type_name: 'PrefGetInput'
			input_fields:    [
				ipc.FieldSpec{
					name: 'key'
					kind: .string_type
				},
			]
			output_kind:     .string_type
		},
		ipc.CommandSpec{
			command:         command_studio_pref_set
			description:     'Persist a studio preference into vulpi.plugins.storage.'
			capability:      command_studio_pref_set
			payload_format:  'json'
			input_type_name: 'PrefSetInput'
			input_fields:    [
				ipc.FieldSpec{
					name: 'key'
					kind: .string_type
				},
				ipc.FieldSpec{
					name: 'value'
					kind: .string_type
				},
			]
			output_kind:     .string_type
		},
	]
}

// studio_default_permissions returns the deny-by-default capability set
// when no explicit `manifest_json` is supplied.
pub fn studio_default_permissions() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for spec in studio_command_specs() {
		perms.grant(capabilities.Capability{
			window:  studio_window
			command: spec.command
			scopes:  [studio_origin]
		})
	}
	return perms
}

// native_menu_items defines the native application menu bar for Desktop Notes Studio.
pub fn native_menu_items() []webview.MenuItem {
	return [
		webview.MenuItem{
			kind:     .submenu
			label:    'File'
			children: [
				webview.MenuItem{
					id:    'file_new'
					label: 'New Note'
				},
				webview.MenuItem{
					id:    'file_open_workspace'
					label: 'Open Workspace Folder...'
				},
				webview.MenuItem{
					id:    'file_export'
					label: 'Stream Export'
				},
			]
		},
		webview.MenuItem{
			kind:     .submenu
			label:    'View'
			children: [
				webview.MenuItem{
					id:    'view_theme'
					label: 'Toggle Theme'
				},
			]
		},
	]
}

// studio_context_menu_items defines the right-click native context menu.
pub fn studio_context_menu_items() []webview.MenuItem {
	return [
		webview.MenuItem{
			id:    'file_new'
			label: 'New Note'
		},
		webview.MenuItem{
			kind: .separator
		},
		webview.MenuItem{
			id:    'file_export'
			label: 'Stream Export'
		},
	]
}

// studio_tray_config returns the validated opt-in system tray config.
pub fn studio_tray_config() webview.TrayConfig {
	return webview.TrayConfig{
		icon_name: 'accessories-text-editor'
		tooltip:   'Vulpi Desktop Notes Studio'
	}
}

// open_workspace_dialog_options returns the native folder picker options.
pub fn open_workspace_dialog_options() webview.DialogOptions {
	return webview.DialogOptions{
		kind:  .folder
		title: 'Select Notes Workspace Folder'
	}
}

fn require_studio_cap(perms capabilities.PermissionSet, command string) ! {
	if !perms.check(command, studio_window, studio_origin) {
		return error('capabilities: command "${command}" denied')
	}
}

fn sanitize_note_name(name string) !string {
	clean := fs.clean_relative(name.trim_space())!
	if clean == '' {
		return error('studio: note name must not be empty')
	}
	if !clean.ends_with('.md') {
		return '${clean}.md'
	}
	return clean
}

// build_app constructs `StudioApp` over `backend`, wiring `ManifestConfig`
// capabilities, `ScopedFs`, `storage.Store`, `osinfo`, `process_info`,
// `log.Logger`, typed `ipc.CommandSpec`s, and `ipc.Channel` streaming.
pub fn build_app(backend runtime.Backend, cfg StudioConfig) !&StudioApp {
	scoped := fs.new_scoped_fs(cfg.workspace_dir)!
	store := storage.new_store(cfg.storage_dir)!
	mut perms := studio_default_permissions()
	if cfg.manifest_json.trim_space() != '' {
		manifest := capabilities.load_manifest_json(cfg.manifest_json)!
		perms = manifest.to_permission_set()
	}
	app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Desktop Notes Studio'
		title:  'Vulpi Desktop Notes Studio'
		width:  1120
		height: 740
	}, backend)!

	mut studio := &StudioApp{
		app:          app
		router:       ipc.new_router()
		perms:        perms
		scoped:       scoped
		store:        store
		logger:       log.new_logger(.info)
		tracker:      process_info.new_tracker()
		binary_store: &ipc.BinaryStore{
			max_total_bytes: ipc.default_max_binary_bytes
		}
	}
	mut b := backend
	if mut b is runtime.WebviewBackend {
		studio.wb = b
	}

	if !studio.scoped.exists('welcome.md') {
		studio.scoped.write('welcome.md', '# Welcome to Vulpi Desktop Notes Studio\n\n- Built with **Vulpi**\n- Served over `vulpi://app/`\n- Streaming export via `ipc.Channel`\n')!
	}

	for spec in studio_command_specs() {
		studio.router.register_spec(spec)!
	}

	studio.register_studio_handlers()!
	return studio
}

fn (mut s StudioApp) register_cmd(command string, handler ipc.Handler) ! {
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

fn (mut s StudioApp) register_studio_handlers() ! {
	mut st := s
	s.register_cmd(command_studio_list_notes, fn [mut st] (_msg ipc.Message) !string {
		require_studio_cap(st.perms, command_studio_list_notes)!
		entries := st.scoped.list('')!
		mut md_files := []string{}
		for entry in entries {
			if entry.ends_with('.md') {
				md_files << entry
			}
		}
		md_files.sort()
		return json2.encode(md_files)
	})!

	s.register_cmd(command_studio_read_note, fn [mut st] (msg ipc.Message) !string {
		require_studio_cap(st.perms, command_studio_read_note)!
		input := json2.decode[NoteNameInput](msg.payload) or {
			return error('studio: invalid NoteNameInput: ${err.msg()}')
		}
		name := sanitize_note_name(input.name)!
		return st.scoped.read(name)!
	})!

	s.register_cmd(command_studio_save_note, fn [mut st] (msg ipc.Message) !string {
		require_studio_cap(st.perms, command_studio_save_note)!
		input := json2.decode[SaveNoteInput](msg.payload) or {
			return error('studio: invalid SaveNoteInput: ${err.msg()}')
		}
		name := sanitize_note_name(input.name)!
		st.scoped.write(name, input.content)!
		st.logger.info('saved note', [
			log.Field{
				key:   'note'
				value: name
			},
			log.Field{
				key:   'bytes'
				value: '${input.content.len}'
			},
		])
		return 'ok'
	})!

	s.register_cmd(command_studio_delete_note, fn [mut st] (msg ipc.Message) !string {
		require_studio_cap(st.perms, command_studio_delete_note)!
		input := json2.decode[NoteNameInput](msg.payload) or {
			return error('studio: invalid NoteNameInput: ${err.msg()}')
		}
		name := sanitize_note_name(input.name)!
		st.scoped.remove(name)!
		st.logger.info('deleted note', [
			log.Field{
				key:   'note'
				value: name
			},
		])
		return 'ok'
	})!

	s.register_cmd(command_studio_pref_get, fn [mut st] (msg ipc.Message) !string {
		require_studio_cap(st.perms, command_studio_pref_get)!
		input := json2.decode[PrefGetInput](msg.payload) or {
			return error('studio: invalid PrefGetInput: ${err.msg()}')
		}
		if !st.store.has(input.key) {
			return ''
		}
		return st.store.get(input.key)!
	})!

	s.register_cmd(command_studio_pref_set, fn [mut st] (msg ipc.Message) !string {
		require_studio_cap(st.perms, command_studio_pref_set)!
		input := json2.decode[PrefSetInput](msg.payload) or {
			return error('studio: invalid PrefSetInput: ${err.msg()}')
		}
		st.store.set(input.key, input.value)!
		return 'ok'
	})!

	s.register_cmd(command_studio_system_info, fn [mut st] (_msg ipc.Message) !string {
		require_studio_cap(st.perms, command_studio_system_info)!
		host := osinfo.info()
		proc := st.tracker.snapshot()
		payload := SystemTelemetry{
			os_name:      host.os_name
			arch:         host.arch
			cpu_cores:    host.cpu_cores
			pid:          proc.pid
			rss_bytes:    proc.rss_bytes
			uptime_ms:    proc.uptime_ms
			notes_root:   st.scoped.root
			storage_root: st.store.root
		}
		return json2.encode(payload)
	})!

	s.register_cmd(command_studio_stream_export, fn [mut st] (msg ipc.Message) !string {
		require_studio_cap(st.perms, command_studio_stream_export)!
		mut channel_id := 'studio-export'
		if msg.payload.trim_space() != '' {
			input := json2.decode[StreamExportInput](msg.payload) or {
				return error('studio: invalid StreamExportInput: ${err.msg()}')
			}
			if input.channel_id.trim_space() != '' {
				channel_id = input.channel_id.trim_space()
			}
		}
		summary := st.stream_export_notes(channel_id)!
		return json2.encode(summary)
	})!
}

// stream_export_notes streams every note in `scoped` over an `ipc.Channel`
// (with backpressure credits and `channel:<id>:data`/`end` events) and
// stores the concatenated Markdown bundle in `vulpi://ipc-bin/`.
pub fn (mut s StudioApp) stream_export_notes(channel_id string) !StreamExportSummary {
	mut ch := s.router.open_channel(channel_id, 4)!
	entries := s.scoped.list('')!
	mut note_names := []string{}
	for entry in entries {
		if entry.ends_with('.md') {
			note_names << entry
		}
	}
	note_names.sort()

	mut bundle_parts := []string{cap: note_names.len}
	mut total_bytes := 0
	for name in note_names {
		body := s.scoped.read(name)!
		total_bytes += body.len
		bundle_parts << '<!-- ${name} -->\n${body}'
		if ch.available_credits() <= 0 {
			ch.ack_credits(4)!
		}
		frame := ch.send_data('{"note":"${name}","bytes":${body.len}}')!
		if s.wb != unsafe { nil } && s.app.window_id > 0 {
			s.wb.emit_event(s.app.window_id, frame.event, ipc.encode_channel_frame(frame)) or {}
		}
	}
	end_frame := s.router.close_channel(channel_id)!
	if s.wb != unsafe { nil } && s.app.window_id > 0 {
		s.wb.emit_event(s.app.window_id, end_frame.event, ipc.encode_channel_frame(end_frame)) or {}
	}

	bundle_bytes := bundle_parts.join('\n\n').bytes()
	bin_payload := ipc.BinaryPayload{
		id:        'bundle-${channel_id}'
		mime_type: 'text/markdown'
		data:      bundle_bytes
	}
	binary_uri := if s.wb != unsafe { nil } {
		s.wb.put_binary(bin_payload)!
	} else {
		s.binary_store.put(bin_payload)!
	}

	return StreamExportSummary{
		channel_id:  channel_id
		note_count:  note_names.len
		total_bytes: total_bytes
		binary_uri:  binary_uri
	}
}
