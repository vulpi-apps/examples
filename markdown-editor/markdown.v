// Pure markdown-to-HTML converter for a small, safe subset.
//
// Supported: ATX headings (# to ######), paragraphs, **bold**, inline
// `code`, fenced code blocks, and [text](url) links. All raw input is
// HTML-escaped first, and javascript:/data:/vbscript: links are not linked,
// so converter output cannot inject markup from the source text.
module main

// escape_html escapes the five markup-significant characters.
pub fn escape_html(s string) string {
	mut out := s.replace('&', '&amp;')
	out = out.replace('<', '&lt;')
	out = out.replace('>', '&gt;')
	out = out.replace('"', '&quot;')
	out = out.replace("'", '&#39;')
	return out
}

fn find_from(s string, sub string, start int) int {
	if sub.len == 0 || start < 0 {
		return -1
	}
	for i := start; i + sub.len <= s.len; i++ {
		if s[i..i + sub.len] == sub {
			return i
		}
	}
	return -1
}

fn is_safe_url(url string) bool {
	lower := url.to_lower().trim_space()
	if lower.starts_with('javascript:') || lower.starts_with('data:') || lower.starts_with('vbscript:') {
		return false
	}
	return true
}

// convert_inline converts inline markup in already-escaped text.
fn convert_inline(escaped string) string {
	mut out := ''
	mut i := 0
	for i < escaped.len {
		if escaped[i..].starts_with('**') {
			end := find_from(escaped, '**', i + 2)
			if end > i + 2 {
				out += '<strong>' + escaped[i + 2..end] + '</strong>'
				i = end + 2
				continue
			}
		}
		if escaped[i] == 96 {
			end := find_from(escaped, '`', i + 1)
			if end > i {
				out += '<code>' + escaped[i + 1..end] + '</code>'
				i = end + 1
				continue
			}
		}
		if escaped[i] == `[` {
			mid := find_from(escaped, '](', i + 1)
			if mid > i {
				end := find_from(escaped, ')', mid + 2)
				if end > mid {
					text := escaped[i + 1..mid]
					url := escaped[mid + 2..end]
					if is_safe_url(url) {
						out += '<a href="' + url + '">' + text + '</a>'
					} else {
						out += text
					}
					i = end + 1
					continue
				}
			}
		}
		out += escaped[i].ascii_str()
		i++
	}
	return out
}

fn heading_level(line string) int {
	mut n := 0
	for n < line.len && line[n] == 35 {
		n++
	}
	if n >= 1 && n <= 6 && n < line.len && line[n] == 32 {
		return n
	}
	return 0
}

// markdown_to_html converts the supported subset to HTML.
pub fn markdown_to_html(input string) string {
	lines := input.split('\n')
	mut blocks := []string{}
	mut para := []string{}
	mut in_code := false
	mut code := []string{}
	for raw in lines {
		line := raw.trim_space()
		if line.starts_with('```') {
			if in_code {
				blocks << '<pre><code>' + escape_html(code.join('\n')) + '</code></pre>'
				code.clear()
				in_code = false
			} else {
				if para.len > 0 {
					blocks << '<p>' + convert_inline(escape_html(para.join(' '))) + '</p>'
					para.clear()
				}
				in_code = true
			}
			continue
		}
		if in_code {
			code << raw
			continue
		}
		if line == '' {
			if para.len > 0 {
				blocks << '<p>' + convert_inline(escape_html(para.join(' '))) + '</p>'
				para.clear()
			}
			continue
		}
		level := heading_level(line)
		if level > 0 {
			if para.len > 0 {
				blocks << '<p>' + convert_inline(escape_html(para.join(' '))) + '</p>'
				para.clear()
			}
			blocks << '<h${level}>' + convert_inline(escape_html(line[level + 1..])) + '</h${level}>'
			continue
		}
		para << line
	}
	if in_code {
		blocks << '<pre><code>' + escape_html(code.join('\n')) + '</code></pre>'
	}
	if para.len > 0 {
		blocks << '<p>' + convert_inline(escape_html(para.join(' '))) + '</p>'
		para.clear()
	}
	return blocks.join('\n')
}
