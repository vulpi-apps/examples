module main

fn test_echo_dispatch_when_granted() {
	assert run_echo('hello')! == 'echo:hello'
}

fn test_capability_deny_by_default() {
	mut router := new_router()
	router.register('echo', echo_handler)
	perms := PermissionSet{}
	dispatch_checked(router, perms, Message{ id: '1', command: 'echo', payload: 'x' }) or {
		assert err.msg().contains('denied')
		return
	}
	assert false, 'expected deny-by-default error'
}

fn test_deny_overrides_allow() {
	mut router := new_router()
	router.register('echo', echo_handler)
	mut perms := PermissionSet{}
	perms.grant('echo')
	perms.revoke('echo')
	assert !perms.check('echo')
	dispatch_checked(router, perms, Message{ id: '1', command: 'echo', payload: 'x' }) or {
		assert err.msg().contains('denied')
		return
	}
	assert false, 'expected deny-overrides-allow error'
}

fn test_unknown_command_fails_closed() {
	mut router := new_router()
	router.register('echo', echo_handler)
	mut perms := PermissionSet{}
	perms.grant('nope')
	dispatch_checked(router, perms, Message{ id: '1', command: 'nope', payload: '' }) or {
		assert err.msg().contains('unknown command')
		return
	}
	assert false, 'expected unknown command error'
}
