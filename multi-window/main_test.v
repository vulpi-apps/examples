module main

fn test_creates_two_distinct_windows() {
	mut backend := MockBackend{}
	ids := run_app(mut backend)!
	assert ids.len == 2
	assert ids[0] != ids[1]
	assert backend.created.len == 2
	assert backend.destroyed == [ids[1], ids[0]]
}

fn test_create_window_validates_input() {
	mut backend := MockBackend{}
	backend.create_window('', 800, 600) or {
		assert err.msg().contains('title must not be empty')
		backend.create_window('X', 0, 600) or {
			assert err.msg().contains('must be positive')
			return
		}
		assert false, 'expected positive-size error'
		return
	}
	assert false, 'expected empty-title error'
}

fn test_destroy_unknown_window_fails() {
	mut backend := MockBackend{}
	backend.destroy_window(99) or {
		assert err.msg().contains('unknown window id')
		return
	}
	assert false, 'expected unknown window error'
}
