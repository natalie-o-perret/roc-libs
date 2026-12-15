## Escape terminal controls and Markdown syntax in untrusted display text.
PrettyText :: [].{
	clean : Str -> Str
	clean = |text| Str.from_utf8_lossy(controls(Str.to_utf8(text), [], False))
		.replace_each("\u(2028)", "\\u2028")
		.replace_each("\u(2029)", "\\u2029")

	## Preserve document whitespace while escaping other terminal controls.
	layout : Str -> Str
	layout = |text| Str.from_utf8_lossy(controls(Str.to_utf8(text), [], True))

	markdown : Str -> Str
	markdown = |text| clean(text)
		.replace_each("&", "&amp;")
		.replace_each("<", "&lt;")
		.replace_each(">", "&gt;")
		.replace_each("\\", "\\\\")
		.replace_each("|", "\\|")
		.replace_each("`", "\\`")
		.replace_each("*", "\\*")
		.replace_each("_", "\\_")
		.replace_each("[", "\\[")
		.replace_each("]", "\\]")
}

controls : List(U8), List(U8), Bool -> List(U8)
controls = |bytes, out, layout| match bytes {
	[] => out
	[0xC2, byte, .. as rest] if byte >= 0x80 and byte <= 0x9F => controls(rest, out.concat(escape(byte)), layout)
	[byte, .. as rest] if layout and (byte == '\n' or byte == '\r' or byte == '\t') => controls(rest, out.append(byte), layout)
	[byte, .. as rest] if byte < 0x20 or byte == 0x7F => controls(rest, out.concat(escape(byte)), layout)
	[byte, .. as rest] => controls(rest, out.append(byte), layout)
}

escape : U8 -> List(U8)
escape = |byte| ['\\', 'u', '0', '0', hex(byte.shr_zf_wrap(4)), hex(byte.bitwise_and(15))]

hex : U8 -> U8
hex = |nibble| if (nibble < 10) '0' + nibble else 'a' + nibble - 10

expect PrettyText.clean("a\n\t\r\u(001B)\u(007F)\u(009B)b") == "a\\u000a\\u0009\\u000d\\u001b\\u007f\\u009bb"
expect PrettyText.clean("é😀") == "é😀"
expect PrettyText.layout("é\n\r\t\u(001b)\u(009b)") == "é\n\r\t\\u001b\\u009b"
expect PrettyText.clean("a\u(2028)b\u(2029)c") == "a\\u2028b\\u2029c"
expect PrettyText.markdown("<x>& a|b *c* [d] `e` \\") == "&lt;x&gt;&amp; a\\|b \\*c\\* \\[d\\] \\`e\\` \\\\"
