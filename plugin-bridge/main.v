// plugin-bridge shows the real Vulpi plugin adapters end to end,
// headless: the actual `vulpi.plugins.adapters` commands are registered
// on a real `vulpi.ipc` router and gated by a deny-by-default
// `vulpi.capabilities` permission set. No webview is opened; in a real
// app the webview bridge dispatches these same commands.
//
// Run `./setup.sh` once so the `vulpi.*` modules resolve (see README),
// then `v run plugin-bridge/`.
module main

import os
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.adapters
import vulpi.plugins.fs
import vulpi.plugins.http
import vulpi.plugins.log

// granted_perms returns permissions for the adapters this example uses,
// scoped to the `main` window. Everything else stays denied.
fn granted_perms() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for command in [adapters.command_fs_read, adapters.command_fs_write, adapters.command_storage_set,
		adapters.command_storage_get, adapters.command_os_info, adapters.command_i18n_locale,
		adapters.command_log_write, adapters.command_http_get] {
		perms.grant(capabilities.Capability{
			window:  'main'
			command: command
		})
	}
	return perms
}

// fake_fetch stands in for the network so the example runs offline. A
// real app injects its own fetcher or uses the default HTTPS one.
fn fake_fetch(url string) !string {
	return 'offline-body-for:${url}'
}

// build_router wires the adapters onto a router rooted at `root`.
fn build_router(root string) !(ipc.Router, &log.Logger) {
	scoped := fs.new_scoped_fs(root)!
	mut logger := log.new_logger(.info)
	client := http.HttpClient{
		allowed_hosts: ['example.com']
		fetch:         fake_fetch
	}
	mut router := ipc.new_router()
	adapters.new_adapters_with_http(scoped, client, mut logger, granted_perms(),
		'main', '').register(mut router)
	return router, &logger
}

fn main() {
	root := os.join_path(os.temp_dir(), 'vulpi-plugin-bridge-example')
	os.mkdir_all(root) or { panic(err) }
	mut router, _ := build_router(root) or { panic(err) }
	steps := [
		[adapters.command_fs_write, 'notes/hello.txt\nhello from the bridge'],
		[adapters.command_fs_read, 'notes/hello.txt'],
		[adapters.command_storage_set, 'theme\ndark'],
		[adapters.command_storage_get, 'theme'],
		[adapters.command_os_info, ''],
		[adapters.command_i18n_locale, ''],
		[adapters.command_http_get, 'https://example.com/'],
		[adapters.command_log_write, 'info:example finished'],
	]
	for i, step in steps {
		result := router.dispatch(ipc.new_message('${i + 1}', step[0], step[1])) or {
			println('${step[0]} -> error: ${err}')
			continue
		}
		println('${step[0]} -> ${result}')
	}
	// Deny-by-default: fs.list was never granted, so it must fail.
	router.dispatch(ipc.new_message('deny-check', adapters.command_fs_list, '')) or {
		println('${adapters.command_fs_list} -> denied as expected: ${err}')
		return
	}
	println('ERROR: fs.list should have been denied')
}
