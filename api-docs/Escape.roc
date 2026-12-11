## Escaping for the two places text goes in a page: HTML, and JSON in a <script>.
Escape :: [].{

	## For text and attribute values.
	html : Str -> Str
	html = |text| Str.from_utf8_lossy(Str.to_utf8(text).join_map(html_byte))

	## A quoted JSON string that's also safe inside `<script>`: `<`, `>` and
	## `&` become `\u003c` and so on, so a value can't close the tag.
	json_string : Str -> Str
	json_string = |text| {
		escaped = Str.from_utf8_lossy(Str.to_utf8(text).join_map(json_byte))
		# JS line terminators, valid in JSON but not in older script parsers
		"\"${escaped.replace_each("\u(2028)", "\\u2028").replace_each("\u(2029)", "\\u2029")}\""
	}

	json_bool : Bool -> Str
	json_bool = |value| match value {
		True => "true"
		False => "false"
	}
}

html_byte : U8 -> List(U8)
html_byte = |byte| match byte {
	'&' => Str.to_utf8("&amp;")
	'<' => Str.to_utf8("&lt;")
	'>' => Str.to_utf8("&gt;")
	'"' => Str.to_utf8("&quot;")
	'\'' => Str.to_utf8("&#39;")
	_ => [byte]
}

json_byte : U8 -> List(U8)
json_byte = |byte| match byte {
	'"' => ['\\', '"']
	'\\' => ['\\', '\\']
	'\n' => ['\\', 'n']
	'\r' => ['\\', 'r']
	'\t' => ['\\', 't']
	'<' | '>' | '&' => unicode_escape(byte)
	_ => if (byte < 0x20) unicode_escape(byte) else [byte]
}

unicode_escape : U8 -> List(U8)
unicode_escape = |byte| Str.to_utf8("\\u00").concat([hex_digit(byte.shr_zf_wrap(4)), hex_digit(byte.bitwise_and(0x0F))])

hex_digit : U8 -> U8
hex_digit = |nibble| if (nibble < 10) '0' + nibble else 'a' + nibble - 10

expect Escape.html("<a href=\"x\">Tom & 'Jerry'</a>") == "&lt;a href=&quot;x&quot;&gt;Tom &amp; &#39;Jerry&#39;&lt;/a&gt;"
expect Escape.json_string("/openapi.json") == "\"/openapi.json\""
expect Escape.json_string("a\"b\\c\nd") == "\"a\\\"b\\\\c\\nd\""
expect Escape.json_string("</script><script>alert(1)</script>") == "\"\\u003c/script\\u003e\\u003cscript\\u003ealert(1)\\u003c/script\\u003e\""
expect Escape.json_string("\u(0001)&") == "\"\\u0001\\u0026\""
expect Escape.json_string("x\u(2028)y") == "\"x\\u2028y\""
