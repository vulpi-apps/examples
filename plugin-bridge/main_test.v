module main

import os
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.runtime

// make_root returns a fresh per-test root under the temp directory.
fn make_root(name string) string {
	root := os.join_path(os.temp_dir(), 'vulpi-plugin-bridge-${name}-${os.getpid()}')
	os.rmdir_all(root) or {}
	os.mkdir_all(root) or { panic(err) }
	return root
}

// test_granted_commands_dispatch dispatches every granted command through
// the real adapters and checks the results round-trip.
fn test_granted_commands_dispatch() {
	root := make_root('granted')
	defer { os.rmdir_all(root) or {} }
	router, _ := build_router(root)!
	assert router.dispatch(ipc.new_message('1', adapters.command_fs_write,
		'a/b.txt\nbridge-data'))! == 'ok'
	assert router.dispatch(ipc.new_message('2', adapters.command_fs_read,
		'a/b.txt'))! == 'bridge-data'
	assert router.dispatch(ipc.new_message('3', adapters.command_storage_set,
		'k\nv1'))! == 'ok'
	assert router.dispatch(ipc.new_message('4', adapters.command_storage_get, 'k'))! == 'v1'
	assert router.dispatch(ipc.new_message('5', adapters.command_http_get,
		'https://example.com/x'))! == 'offline-body-for:https://example.com/x'
	os_info := router.dispatch(ipc.new_message('6', adapters.command_os_info, ''))!
	assert os_info.contains('"os_name"')
	locale := router.dispatch(ipc.new_message('7', adapters.command_i18n_locale, ''))!
	assert locale.contains('"locale"')
	proc := router.dispatch(ipc.new_message('8', adapters.command_process_info, ''))!
	assert proc.contains('"pid"')
}

// test_build_app_with_mock_backend exercises the canonical runtime seam.
fn test_build_app_with_mock_backend() {
	root := make_root('mock-app')
	defer { os.rmdir_all(root) or {} }
	mut backend := &runtime.MockBackend{}
	mut app, _, _ := build_app(backend, root)!
	app.run()!
	assert app.dispatch_command(adapters.command_storage_set, 'mode\ntest')! == 'ok'
	assert app.dispatch_command(adapters.command_storage_get, 'mode')! == 'test'
	app.shutdown()!
	assert backend.created_count() == 1
	assert backend.destroyed_count() == 1
}

// test_ungranted_command_is_denied proves deny-by-default through the
// same router: `fs.list` was never granted, so dispatch must fail.
fn test_ungranted_command_is_denied() {
	root := make_root('denied')
	defer { os.rmdir_all(root) or {} }
	router, _ := build_router(root)!
	router.dispatch(ipc.new_message('1', adapters.command_fs_list, '')) or {
		assert err.msg().len > 0
		return
	}
	assert false, 'fs.list must be denied without a grant'
}

// test_unknown_command_fails_closed checks the router rejects commands
// nobody registered.
fn test_unknown_command_fails_closed() {
	root := make_root('unknown')
	defer { os.rmdir_all(root) or {} }
	router, _ := build_router(root)!
	router.dispatch(ipc.new_message('1', 'nope.nope', '')) or { return }
	assert false, 'unknown commands must fail'
}
