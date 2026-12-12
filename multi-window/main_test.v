module main

import vulpi.runtime

fn test_creates_two_distinct_windows_and_destroys_in_reverse() {
	mut backend := &runtime.MockBackend{}
	mut b := runtime.Backend(backend)
	ids := create_window_pair(mut b, true)!
	assert ids.len == 2
	assert ids[0] != ids[1]
	assert backend.created == ids
	assert backend.destroyed == [ids[1], ids[0]]
}

fn test_build_app_and_window_status_command() {
	mut backend := &runtime.MockBackend{}
	mut app := build_app(backend)!
	app.run()!
	assert app.dispatch_command(command_window_status, '')! == '{"windows":2}'
	app.shutdown()!
	assert backend.created_count() == 1
	assert backend.destroyed_count() == 1
}

fn test_mock_backend_validates_window_input_and_unknown_destroy() {
	mut backend := &runtime.MockBackend{}
	backend.create_window('', 800, 600) or {
		assert err.msg().contains('title must not be empty')
		backend.create_window('X', 0, 600) or {
			assert err.msg().contains('must be positive')
			backend.destroy_window(99) or {
				assert err.msg().contains('unknown window id')
				return
			}
			assert false, 'expected unknown window error'
			return
		}
		assert false, 'expected positive-size error'
		return
	}
	assert false, 'expected empty-title error'
}

fn test_create_window_pair_propagates_backend_failure() {
	mut backend := &runtime.MockBackend{
		fail_create: true
	}
	mut b := runtime.Backend(backend)
	create_window_pair(mut b, true) or {
		assert err.msg().contains('create_window failed')
		return
	}
	assert false, 'expected create_window failure'
}
