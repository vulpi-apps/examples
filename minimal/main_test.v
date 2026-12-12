module main

fn test_run_app_lifecycle_order() {
	mut backend := MockBackend{}
	events := run_app(mut backend)
	assert events.len == 10
	assert events[0] == 'runtime.init'
	assert events[1].starts_with('window.create')
	assert events.last() == 'runtime.shutdown'
}

fn test_run_app_records_on_backend() {
	mut backend := MockBackend{}
	_ := run_app(mut backend)
	assert backend.events.len == 10
}
