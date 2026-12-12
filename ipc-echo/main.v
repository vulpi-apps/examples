// Example ipc-echo dispatches an "echo" command through a router gated by
// a deny-by-default permission set. It mirrors vulpi.ipc.Router (unknown
// commands fail closed) and vulpi.capabilities.PermissionSet (deny
// overrides allow) with no webview or GUI.
module main

// Message is a single IPC request.
pub struct Message {
pub:
	id      string
	command string
	payload string
}

// Handler handles one IPC message.
pub type Handler = fn (msg Message) !string

// Router routes messages to handlers by command name.
pub struct Router {
mut:
	handlers map[string]Handler
}

// new_router returns an empty Router.
pub fn new_router() Router {
	return Router{}
}

// register registers handler for command.
pub fn (mut r Router) register(command string, handler Handler) {
	r.handlers[command] = handler
}

// has_handler reports whether command is registered.
pub fn (r Router) has_handler(command string) bool {
	return command in r.handlers
}

// dispatch invokes the handler for msg.command, failing closed otherwise.
pub fn (r Router) dispatch(msg Message) !string {
	if msg.command == '' {
		return error('ipc: empty command')
	}
	handler := r.handlers[msg.command] or { return error('ipc: unknown command "${msg.command}"') }
	return handler(msg)
}

// PermissionSet is deny-by-default: a command is allowed only when granted
// and not revoked. It mirrors the vulpi.capabilities allow/deny rule for
// the single-window, no-origin case used by this example.
pub struct PermissionSet {
pub mut:
	allow []string
	deny  []string
}

// grant allows command.
pub fn (mut s PermissionSet) grant(command string) {
	s.allow << command
}

// revoke denies command, overriding any grant.
pub fn (mut s PermissionSet) revoke(command string) {
	s.deny << command
}

// check reports whether command is allowed.
pub fn (s PermissionSet) check(command string) bool {
	if command in s.deny {
		return false
	}
	return command in s.allow
}

// dispatch_checked checks permission before routing msg.
pub fn dispatch_checked(r Router, s PermissionSet, msg Message) !string {
	if !s.check(msg.command) {
		return error('capabilities: command "${msg.command}" denied')
	}
	return r.dispatch(msg)
}

fn echo_handler(msg Message) !string {
	return 'echo:${msg.payload}'
}

// run_echo registers echo, grants it, and dispatches one message.
pub fn run_echo(payload string) !string {
	mut router := new_router()
	router.register('echo', echo_handler)
	mut perms := PermissionSet{}
	perms.grant('echo')
	return dispatch_checked(router, perms, Message{
		id:      '1'
		command: 'echo'
		payload: payload
	})
}

fn main() {
	result := run_echo('hello') or { panic(err.msg()) }
	println(result)
	println('ipc-echo: dispatched echo command (headless, no webview opened)')
}
