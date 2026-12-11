## Re-indent JSON for humans, two spaces per level.
JsonPretty :: [].{

	## Pretty-print JSON bytes without parsing them, so any JSON value works,
	## whatever its shape. Whitespace outside strings is dropped and replaced,
	## and empty objects and arrays stay on one line: `{}` and `[]`.
	## Invalid JSON is not rejected: it comes out re-indented as best effort.
	format : List(U8) -> List(U8)
	format = |bytes| bytes.fold({ out: [], depth: 0, mode: Code }, step).out

	## Same as [format], for JSON already held in a `Str`.
	format_str : Str -> Str
	format_str = |json| Str.from_utf8_lossy(format(Str.to_utf8(json)))
}

## `Opened` is right after `{` or `[`, before we know if the container is empty.
State : { out : List(U8), depth : U64, mode : [Code, Opened, InStr, Escaped] }

step : State, U8 -> State
step = |s, b| match s.mode {
	InStr => match b {
		'\\' => { ..s, out: s.out.append(b), mode: Escaped }
		'"' => { ..s, out: s.out.append(b), mode: Code }
		_ => { ..s, out: s.out.append(b) }
	}
	Escaped => { ..s, out: s.out.append(b), mode: InStr }
	Code => if (is_space(b)) s else code(s, b)
	Opened =>
		if (is_space(b))
			s
		else if (b == '}' or b == ']')
			{ out: s.out.append(b), depth: s.depth.minus_saturated(1), mode: Code }
		else
			code({ ..s, out: s.out.concat(newline(s.depth)) }, b)
}

code : State, U8 -> State
code = |s, b| match b {
	'{' | '[' => { out: s.out.append(b), depth: s.depth + 1, mode: Opened }
	# saturate so stray closing brackets can't underflow
	'}' | ']' => {
		depth = s.depth.minus_saturated(1)
		{ out: s.out.concat(newline(depth)).append(b), depth, mode: Code }
	}
	',' => { ..s, out: s.out.append(b).concat(newline(s.depth)), mode: Code }
	':' => { ..s, out: s.out.concat([':', ' ']), mode: Code }
	'"' => { ..s, out: s.out.append(b), mode: InStr }
	_ => { ..s, out: s.out.append(b), mode: Code }
}

is_space : U8 -> Bool
is_space = |b| b == ' ' or b == '\n' or b == '\r' or b == '\t'

newline : U64 -> List(U8)
newline = |depth| ['\n'].concat(List.repeat(' ', depth * 2))

expect JsonPretty.format_str("{\"a\":[1,2],\"b\":{}}") == "{\n  \"a\": [\n    1,\n    2\n  ],\n  \"b\": {}\n}"
expect JsonPretty.format_str("[\"x,{\\\"y\\\":[]}\" , [ ]]") == "[\n  \"x,{\\\"y\\\":[]}\",\n  []\n]"
expect JsonPretty.format_str(" 42 ") == "42"
expect JsonPretty.format_str("]]") == "\n]\n]"
