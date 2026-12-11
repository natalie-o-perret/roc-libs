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
step = |state, byte| match state.mode {
	InStr => match byte {
		'\\' => { ..state, out: state.out.append(byte), mode: Escaped }
		'"' => { ..state, out: state.out.append(byte), mode: Code }
		_ => { ..state, out: state.out.append(byte) }
	}
	Escaped => { ..state, out: state.out.append(byte), mode: InStr }
	Code => if (is_space(byte)) state else code(state, byte)
	Opened =>
		if (is_space(byte))
			state
		else if (byte == '}' or byte == ']')
			{ out: state.out.append(byte), depth: state.depth.minus_saturated(1), mode: Code }
		else
			code({ ..state, out: state.out.concat(newline(state.depth)) }, byte)
}

code : State, U8 -> State
code = |state, byte| match byte {
	'{' | '[' => { out: state.out.append(byte), depth: state.depth + 1, mode: Opened }
	# saturate so stray closing brackets can't underflow
	'}' | ']' => {
		depth = state.depth.minus_saturated(1)
		{ out: state.out.concat(newline(depth)).append(byte), depth, mode: Code }
	}
	',' => { ..state, out: state.out.append(byte).concat(newline(state.depth)), mode: Code }
	':' => { ..state, out: state.out.concat([':', ' ']), mode: Code }
	'"' => { ..state, out: state.out.append(byte), mode: InStr }
	_ => { ..state, out: state.out.append(byte), mode: Code }
}

is_space : U8 -> Bool
is_space = |byte| byte == ' ' or byte == '\n' or byte == '\r' or byte == '\t'

newline : U64 -> List(U8)
newline = |depth| ['\n'].concat(List.repeat(' ', depth * 2))

expect JsonPretty.format_str("{\"a\":[1,2],\"b\":{}}") == "{\n  \"a\": [\n    1,\n    2\n  ],\n  \"b\": {}\n}"
expect JsonPretty.format_str("[\"x,{\\\"y\\\":[]}\" , [ ]]") == "[\n  \"x,{\\\"y\\\":[]}\",\n  []\n]"
expect JsonPretty.format_str(" 42 ") == "42"
expect JsonPretty.format_str("]]") == "\n]\n]"
