module main

import vulpi.capabilities
import vulpi.ipc
import vulpi.runtime

fn test_echo_dispatch_when_granted() {
	mut backend := &runtime.MockBackend{}
	mut app := build_app(backend)!
	app.run()!
	assert app.dispatch_command(command_echo, 'hello')! == 'echo:hello'
	app.shutdown()!
	assert backend.created_count() == 1
	assert backend.destroyed_count() == 1
}

fn test_capability_deny_by_default() {
	perms := capabilities.new_permission_set()
	router := build_echo_router(perms, echo_window, echo_origin)!
	dispatch_checked(router, perms, echo_window, echo_origin, ipc.new_message('1', command_echo,
		'x')) or {
		assert err.msg().contains('denied')
		return
	}
	assert false, 'expected deny-by-default error'
}

fn test_deny_overrides_allow() {
	mut perms := echo_permissions()
	perms.revoke(capabilities.Capability{
		window:  echo_window
		command: command_echo
		scopes:  [echo_origin]
	})
	assert !perms.check(command_echo, echo_window, echo_origin)
	router := build_echo_router(perms, echo_window, echo_origin)!
	dispatch_checked(router, perms, echo_window, echo_origin, ipc.new_message('1', command_echo,
		'x')) or {
		assert err.msg().contains('denied')
		return
	}
	assert false, 'expected deny-overrides-allow error'
}

fn test_unknown_command_fails_closed() {
	mut perms := echo_permissions()
	perms.grant(capabilities.Capability{
		window:  echo_window
		command: 'nope'
		scopes:  [echo_origin]
	})
	router := build_echo_router(perms, echo_window, echo_origin)!
	dispatch_checked(router, perms, echo_window, echo_origin, ipc.new_message('1', 'nope',
		'')) or {
		assert err.msg().contains('unknown command')
		return
	}
	assert false, 'expected unknown command error'
}

fn test_command_spec_emits_ts_bindings() {
	router := build_echo_router(echo_permissions(), echo_window, echo_origin)!
	ts := ipc.generate_typescript_bindings(router.specs())
	assert ts.contains('export interface EchoInput')
	assert ts.contains('async echo(input: EchoInput): Promise<string>')
}
