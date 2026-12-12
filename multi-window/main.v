// Example multi-window creates two windows through a mock runtime backend.
//
// It mirrors vulpi.runtime.MockBackend (created/destroyed window ids,
// validation, fail-closed destroy) with no display or native window.
module main

// MockBackend is an in-memory backend mirroring vulpi.runtime.MockBackend.
pub struct MockBackend {
pub mut:
	// created lists backend ids handed out by create_window, in order.
	created []int
	// destroyed lists backend ids passed to destroy_window, in order.
	destroyed []int
mut:
	next_id int = 1
}

// create_window records and returns a new mock window id.
pub fn (mut b MockBackend) create_window(title string, width int, height int) !int {
	if title.len == 0 {
		return error('multi-window: title must not be empty')
	}
	if width <= 0 || height <= 0 {
		return error('multi-window: width and height must be positive')
	}
	id := b.next_id
	b.next_id++
	b.created << id
	println('[mock] window.create id=${id} title="${title}" width=${width} height=${height}')
	return id
}

// destroy_window records a destroyed id, or fails for an unknown id.
pub fn (mut b MockBackend) destroy_window(id int) ! {
	if id !in b.created {
		return error('multi-window: unknown window id ${id}')
	}
	if id in b.destroyed {
		return error('multi-window: window id ${id} already destroyed')
	}
	b.destroyed << id
	println('[mock] window.destroy id=${id}')
}

// run_app creates two windows and destroys them in reverse order.
pub fn run_app(mut backend MockBackend) ![]int {
	main_id := backend.create_window('Main', 800, 600)!
	second_id := backend.create_window('Inspector', 400, 600)!
	backend.destroy_window(second_id)!
	backend.destroy_window(main_id)!
	return backend.created.clone()
}

fn main() {
	mut backend := MockBackend{}
	ids := run_app(mut backend) or { panic(err.msg()) }
	println('multi-window: created ${ids.len} windows ${ids} destroyed=${backend.destroyed.len} (headless, no window opened)')
}
