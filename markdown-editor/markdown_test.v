module main

fn test_headings_and_paragraph() {
	assert markdown_to_html('# Hello') == '<h1>Hello</h1>'
	assert markdown_to_html('### Sub') == '<h3>Sub</h3>'
	assert markdown_to_html('plain') == '<p>plain</p>'
	assert markdown_to_html('#notheading') == '<p>#notheading</p>'
}

fn test_bold_code_link() {
	out := markdown_to_html('a **b** and `c` and [V](https://vlang.io)')
	assert out == '<p>a <strong>b</strong> and <code>c</code> and <a href="https://vlang.io">V</a></p>'
}

fn test_xss_is_escaped() {
	out := markdown_to_html('<script>alert("x")</script>')
	assert !out.contains('<script>')
	assert out.contains('&lt;script&gt;')
	assert out.contains('&quot;x&quot;')
}

fn test_dangerous_link_not_linked() {
	out := markdown_to_html('[click](javascript:alert(1))')
	assert !out.contains('href')
	assert !out.contains('javascript:')
}

fn test_fenced_code_escapes_html() {
	out := markdown_to_html('```\n<b>hi</b>\n```')
	assert out == '<pre><code>&lt;b&gt;hi&lt;/b&gt;</code></pre>'
}

fn test_escape_html() {
	assert escape_html('<a & "b">') == '&lt;a &amp; &quot;b&quot;&gt;'
}
