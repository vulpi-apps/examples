// Example markdown-editor converts a sample document with markdown_to_html
// and prints the result. No GUI editor is launched.
module main

fn main() {
	sample := '# Title\n\nHello **world**, read `code` and [V](https://vlang.io).\n\n<script>alert(1)</script>'
	println(markdown_to_html(sample))
	println('markdown-editor: converted ${sample.len} bytes (headless, no editor opened)')
}
