#!/usr/bin/env -S v run

// Links the Vulpi framework repo root (root-module layout) into ~/.vmodules so
// this example can import the real `vulpi.*` modules. Idempotent and
// reversible: remove ~/.vmodules/vulpi to undo it.
//
// Usage: v run setup.vsh [path-to-vulpi-repo]
// Default: $VULPI_REPO when set, or ~/.ai-workspace/repos/github.com/vulpi-apps/vulpi.

fn print_usage() {
	println('Usage: v run setup.vsh [path-to-vulpi-repo]')
	println('')
	println('Links the Vulpi framework repo root into ~/.vmodules/vulpi.')
	println('Default: $VULPI_REPO when set, or ~/.ai-workspace/repos/github.com/vulpi-apps/vulpi.')
}

fn main() {
	mut raw_args := arguments()[1..].clone()
	if raw_args.len > 0 && raw_args[0] == '--' {
		raw_args = raw_args[1..].clone()
	}
	if raw_args.len > 0 && (raw_args[0] == '-h' || raw_args[0] == '--help') {
		print_usage()
		exit(0)
	}
	if raw_args.len > 1 {
		eprintln('setup: expected at most one repository path argument')
		print_usage()
		exit(2)
	}

	home := home_dir()
	default_repo := join_path(home, '.ai-workspace', 'repos', 'github.com', 'vulpi-apps',
		'vulpi')
	env_repo := getenv('VULPI_REPO')
	raw_repo := if raw_args.len == 1 && raw_args[0] != '' {
		raw_args[0]
	} else if env_repo != '' {
		env_repo
	} else {
		default_repo
	}
	repo := abs_path(raw_repo)

	if !is_dir(join_path(repo, 'ipc')) {
		eprintln('setup: no vulpi modules found under ${repo} (expected ${join_path(repo, 'ipc')} from the root-module layout)')
		eprintln('setup: pass the vulpi repo path or set VULPI_REPO')
		exit(1)
	}

	vmodules_root := join_path(home, '.vmodules')
	mkdir_all(vmodules_root) or {
		eprintln('setup: failed to create ${vmodules_root}: ${err.msg()}')
		exit(1)
	}

	link_path := join_path(vmodules_root, 'vulpi')
	if is_link(link_path) || exists(link_path) {
		current := readlink(link_path) or { '' }
		if current == repo || (exists(link_path) && real_path(link_path) == real_path(repo)) {
			println('setup: ${link_path} already points at ${repo}')
			exit(0)
		}
		eprintln('setup: ${link_path} already exists; remove it first if you want to repoint it')
		exit(1)
	}

	symlink(repo, link_path) or {
		$if windows {
			// Fall back to a directory junction on Windows hosts without Developer Mode.
			cmd_exe := find_abs_path_of_executable('cmd.exe') or { 'cmd.exe' }
			mut p := new_process(cmd_exe)
			p.set_args(['/c', 'mklink', '/J', link_path, repo])
			p.set_redirect_stdio_merged()
			p.run()
			if p.status == .aborted {
				p.close()
				eprintln('setup: failed to link ${link_path} -> ${repo}: ${err.msg()}')
				exit(1)
			}
			out := p.stdout_slurp()
			p.wait()
			code := p.code
			p.close()
			if code != 0 {
				eprintln('setup: failed to link ${link_path} -> ${repo}: ${out.trim_space()}')
				exit(1)
			}
		} $else {
			eprintln('setup: failed to link ${link_path} -> ${repo}: ${err.msg()}')
			exit(1)
		}
	}
	println('setup: linked ${link_path} -> ${repo}')
}
