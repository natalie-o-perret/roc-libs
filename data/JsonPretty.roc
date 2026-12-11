## Re-indent JSON for humans, two spaces per level.
JsonPretty :: [].{

	## Pretty-print JSON bytes without parsing them, so any JSON value works,
	## whatever its shape. Whitespace outside strings is dropped and replaced,
	## and empty objects and arrays stay on one line: `{}` and `[]`.
	## Invalid JSON is not rejected: it comes out re-indented as best effort.
	format : List(U8) -> List(U8)
	format = |bytes| {
		start = ({ depth: 0, mode: Code }, [])
		(_, out) = bytes.fold(
			start,
			|(ctx, emitted), byte| {
				(next, emit) = step(ctx, byte)
				(next, emitted.concat(emit))
			},
		)
		out
	}

	## Same as [format], for JSON already held in a `Str`.
	format_str : Str -> Str
	format_str = |json| Str.from_utf8_lossy(format(Str.to_utf8(json)))
}

## Where we are in the JSON text. `Opened` is right after `{` or `[`,
## before we know if the container is empty.
Ctx : { depth : U64, mode : [Code, Opened, InStr, Escaped] }

## Pure transition: the next context, and the bytes to emit for this one.
step : Ctx, U8 -> (Ctx, List(U8))
step = |ctx, byte| match ctx.mode {
	InStr => match byte {
		'\\' => ({ ..ctx, mode: Escaped }, [byte])
		'"' => ({ ..ctx, mode: Code }, [byte])
		_ => (ctx, [byte])
	}
	Escaped => ({ ..ctx, mode: InStr }, [byte])
	Code => if (is_space(byte)) (ctx, []) else code(ctx, byte)
	Opened =>
		if (is_space(byte))
			(ctx, [])
		else if (byte == '}' or byte == ']')
			({ depth: ctx.depth.minus_saturated(1), mode: Code }, [byte])
		else {
			(next, emit) = code(ctx, byte)
			(next, newline(ctx.depth).concat(emit))
		}
}

code : Ctx, U8 -> (Ctx, List(U8))
code = |ctx, byte| match byte {
	'{' | '[' => ({ depth: ctx.depth + 1, mode: Opened }, [byte])
	# saturate so stray closing brackets can't underflow
	'}' | ']' => {
		depth = ctx.depth.minus_saturated(1)
		({ depth, mode: Code }, newline(depth).concat([byte]))
	}
	',' => ({ ..ctx, mode: Code }, [','].concat(newline(ctx.depth)))
	':' => ({ ..ctx, mode: Code }, [':', ' '])
	'"' => ({ ..ctx, mode: InStr }, [byte])
	_ => ({ ..ctx, mode: Code }, [byte])
}

is_space : U8 -> Bool
is_space = |byte| byte == ' ' or byte == '\n' or byte == '\r' or byte == '\t'

newline : U64 -> List(U8)
newline = |depth| ['\n'].concat(List.repeat(' ', depth * 2))

expect JsonPretty.format_str("{\"a\":[1,2],\"b\":{}}") == "{\n  \"a\": [\n    1,\n    2\n  ],\n  \"b\": {}\n}"
expect JsonPretty.format_str("[\"x,{\\\"y\\\":[]}\" , [ ]]") == "[\n  \"x,{\\\"y\\\":[]}\",\n  []\n]"
expect JsonPretty.format_str(" 42 ") == "42"
expect JsonPretty.format_str("]]") == "\n]\n]"
expect step({ depth: 1, mode: Code }, ',') == ({ depth: 1, mode: Code }, [',', '\n', ' ', ' '])
expect step({ depth: 1, mode: InStr }, ' ') == ({ depth: 1, mode: InStr }, [' '])
