## Re-indent JSON for humans, two spaces per level.
JsonPretty :: [].{

	## Pretty-print JSON bytes without parsing them, so any JSON value works,
	## whatever its shape. Whitespace outside strings is dropped and replaced,
	## and empty objects and arrays stay on one line: `{}` and `[]`.
	## Invalid JSON is not rejected: it comes out re-indented as best effort.
	format : List(U8) -> List(U8)
	format = |bytes| {
		var $out = []
		var $depth = 0
		var $in_str = False
		var $escaped = False
		var $opened = False

		for b in bytes {
			if $in_str {
				$out = $out.append(b)
				if $escaped {
					$escaped = False
				} else if b == '\\' {
					$escaped = True
				} else if b == '"' {
					$in_str = False
				}
			} else if b == ' ' or b == '\n' or b == '\r' or b == '\t' {
				{}
			} else if $opened and (b == '}' or b == ']') {
				$opened = False
				$depth = $depth - 1
				$out = $out.append(b)
			} else {
				if $opened {
					$opened = False
					$out = $out.concat(newline($depth))
				}
				if b == '{' or b == '[' {
					$out = $out.append(b)
					$depth = $depth + 1
					$opened = True
				} else if b == '}' or b == ']' {
					# saturate so stray closing brackets can't underflow
					$depth = $depth.minus_saturated(1)
					$out = $out.concat(newline($depth)).append(b)
				} else if b == ',' {
					$out = $out.append(b).concat(newline($depth))
				} else if b == ':' {
					$out = $out.append(b).append(' ')
				} else {
					if b == '"' {
						$in_str = True
					}
					$out = $out.append(b)
				}
			}
		}
		$out
	}

	## Same as [format], for JSON already held in a `Str`.
	format_str : Str -> Str
	format_str = |json| Str.from_utf8_lossy(format(Str.to_utf8(json)))
}

newline : U64 -> List(U8)
newline = |depth| ['\n'].concat(List.repeat(' ', depth * 2))

expect JsonPretty.format_str("{\"a\":[1,2],\"b\":{}}") == "{\n  \"a\": [\n    1,\n    2\n  ],\n  \"b\": {}\n}"
expect JsonPretty.format_str("[\"x,{\\\"y\\\":[]}\" , [ ]]") == "[\n  \"x,{\\\"y\\\":[]}\",\n  []\n]"
expect JsonPretty.format_str(" 42 ") == "42"
expect JsonPretty.format_str("]]") == "\n]\n]"
