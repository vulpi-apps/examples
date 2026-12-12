// Example notes is a persistent Vulpi v0.14.0 notes desktop application.
//
// It uses the canonical `build_app(backend runtime.Backend, data_dir string)`
// seam: `main.v` opens a real `runtime.WebviewBackend` serving `index.html`
// at `vulpi://app/index.html` (via `$embed_file('index.html')`), while
// `main_test.v` exercises persistence across restarts via `runtime.MockBackend`.
module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.osinfo
import vulpi.plugins.storage
import vulpi.runtime

const command_notes_save = 'notes.save'
const command_notes_list = 'notes.list'
const notes_window = 'main'
const notes_origin = 'vulpi://app'
const count_key = 'count'

// NotesStore is a persistent store for notes, in save order.
pub struct NotesStore {
pub mut:
	// notes holds the saved note texts, in save order.
	notes []string
mut:
	// backing is the storage-plugin store notes persist through.
	backing storage.Store
}

// new_notes_store returns a heap NotesStore persisted under `data_dir`,
// loading any notes a previous store wrote to the same directory.
pub fn new_notes_store(data_dir string) !&NotesStore {
	backing := storage.new_store(data_dir)!
	mut store := &NotesStore{
		backing: backing
	}
	if backing.has(count_key) {
		saved := backing.get(count_key)!
		total := saved.int()
		if total < 0 || '${total}' != saved {
			return error('vulpi.notes: corrupt note count: "${saved}"')
		}
		for i in 1 .. total + 1 {
			store.notes << backing.get('note-${i}')!
		}
	}
	return store
}

// save appends `text` as a note, persists it through the storage plugin,
// and returns `ok`.
pub fn (mut s NotesStore) save(text string) !string {
	if text.trim_space() == '' {
		return error('vulpi.notes: note text must not be empty')
	}
	next := s.notes.len + 1
	s.backing.set('note-${next}', text)!
	s.backing.set(count_key, '${next}')!
	s.notes << text
	return 'ok'
}

// list returns the saved notes joined by a newline, or an empty string
// when no notes are saved.
pub fn (s NotesStore) list() string {
	return s.notes.join('\n')
}

// count returns how many notes are saved.
pub fn (s NotesStore) count() int {
	return s.notes.len
}

// require_capability returns an error unless `perms` allows `command`
// for the notes window and origin.
pub fn require_capability(perms capabilities.PermissionSet, command string) ! {
	if !perms.check(command, notes_window, notes_origin) {
		return error('vulpi.notes: capability denied for command "${command}"')
	}
}

// build_app creates the notes application on `backend` persisted under
// `data_dir`, grants only `notes.save` and `notes.list` for `vulpi://app`,
// and registers both commands on `app` and `WebviewBackend`.
pub fn build_app(backend runtime.Backend, data_dir string) !runtime.App {
	mut app := runtime.new_app(runtime.AppConfig{
		name:   'Vulpi Notes'
		title:  'Vulpi Notes'
		width:  800
		height: 600
	}, backend)!
	mut perms := capabilities.new_permission_set()
	perms.grant(capabilities.Capability{
		window:  notes_window
		command: command_notes_save
		scopes:  [notes_origin]
	})
	perms.grant(capabilities.Capability{
		window:  notes_window
		command: command_notes_list
		scopes:  [notes_origin]
	})
	mut store := new_notes_store(data_dir)!
	app.register_command_handler(command_notes_save, fn [perms, mut store] (arg string) !string {
		require_capability(perms, command_notes_save)!
		return store.save(arg)!
	})!
	app.register_command_handler(command_notes_list, fn [perms, store] (_arg string) !string {
		require_capability(perms, command_notes_list)!
		return store.list()
	})!
	mut b := backend
	if mut b is runtime.WebviewBackend {
		b.grant_capability(capabilities.Capability{
			window:  notes_window
			command: command_notes_save
			scopes:  [notes_origin]
		})
		b.grant_capability(capabilities.Capability{
			window:  notes_window
			command: command_notes_list
			scopes:  [notes_origin]
		})
		b.register_command(command_notes_save, fn [perms, mut store] (msg ipc.Message) !string {
			require_capability(perms, command_notes_save)!
			return store.save(msg.payload)!
		})
		b.register_command(command_notes_list, fn [perms, store] (_msg ipc.Message) !string {
			require_capability(perms, command_notes_list)!
			return store.list()
		})
	}
	return app
}

// default_data_dir returns an OS-conventional user data directory for Vulpi Notes.
pub fn default_data_dir() string {
	dirs := osinfo.standard_dirs()
	base := if dirs.data_dir != '' { dirs.data_dir } else { os.temp_dir() }
	return os.join_path(base, 'vulpi-notes')
}

fn resolve_data_dir(is_smoke bool) string {
	configured := os.getenv('VULPI_NOTES_DATA_DIR')
	if configured != '' {
		return configured
	}
	if is_smoke {
		dir := os.join_path(os.temp_dir(), 'vulpi-notes-smoke-${os.getpid()}')
		os.rmdir_all(dir) or {}
		return dir
	}
	return default_data_dir()
}

// fail_exit prints a structured error message and exits with a non-zero status.
fn fail_exit(err IError) {
	eprintln(err.msg())
	code := err.code()
	exit(if code > 0 { code } else { 1 })
}

fn main() {
	is_smoke := '--smoke' in os.args || os.getenv('VULPI_HEADLESS_SMOKE') == '1'
	data_dir := resolve_data_dir(is_smoke)
	html_file := $embed_file('index.html')
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:                notes_window
		url:                        '${notes_origin}/index.html'
		visible:                    !is_smoke
		exit_on_last_window_closed: true
		assets:                     {
			'index.html': html_file.to_bytes()
		}
	}) or {
		fail_exit(err)
		return
	}
	mut app := build_app(wb, data_dir) or {
		fail_exit(err)
		return
	}
	app.run() or {
		fail_exit(err)
		return
	}
	if is_smoke {
		defer { os.rmdir_all(data_dir) or {} }
		app.dispatch_command(command_notes_save, 'First note') or {
			fail_exit(err)
			return
		}
		app.dispatch_command(command_notes_save, 'Second note') or {
			fail_exit(err)
			return
		}
		listed := app.dispatch_command(command_notes_list, '') or {
			fail_exit(err)
			return
		}
		app.shutdown() or {
			fail_exit(err)
			return
		}
		restarted := new_notes_store(data_dir) or {
			fail_exit(err)
			return
		}
		println('notes: smoke ok count=${restarted.count()} notes="${listed.replace('\n', '|')}" state=${app.state}')
		return
	}
	wb.run() or { fail_exit(err) }
}
