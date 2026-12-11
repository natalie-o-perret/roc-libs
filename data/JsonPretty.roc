## Re-indent JSON for humans, two spaces per level.
JsonPretty :: [].{

	## Re-indent JSON bytes without parsing or validating them, so any JSON works,
	## whatever its shape. Whitespace outside strings is dropped and replaced,
	## and empty objects and arrays stay on one line: `{}` and `[]`.
	## Invalid JSON is not rejected: it comes out re-indented as best effort.
	reindent : List(U8) -> List(U8)
	reindent = |bytes| {
		start = ({ depth: 0, mode: Code }, [])
		(_, out) = bytes.fold(
			start,
			|(ctx, emitted), byte| {
				(next, emit) = step(ctx, byte)
				(next, write(emitted, emit))
			},
		)
		out
	}

	## Same as [reindent], for JSON already held in a `Str`.
	reindent_str : Str -> Str
	reindent_str = |json| Str.from_utf8_lossy(reindent(Str.to_utf8(json)))
}

## Where we are in the JSON text. `Opened` is right after `{` or `[`,
## before we know if the container is empty.
Ctx : { depth : U64, mode : [Code, Opened, InStr, Escaped] }

## What a step outputs. `One` avoids allocating a list for the common case.
Emit : [None, One(U8), Many(List(U8))]

write : List(U8), Emit -> List(U8)
write = |out, emit| match emit {
	None => out
	One(byte) => out.append(byte)
	Many(bytes) => out.concat(bytes)
}

## Pure transition: the next context, and what to emit for this byte.
step : Ctx, U8 -> (Ctx, Emit)
step = |ctx, byte| match ctx.mode {
	InStr => match byte {
		'\\' => ({ ..ctx, mode: Escaped }, One(byte))
		'"' => ({ ..ctx, mode: Code }, One(byte))
		_ => (ctx, One(byte))
	}
	Escaped => ({ ..ctx, mode: InStr }, One(byte))
	Code => if (is_space(byte)) (ctx, None) else code(ctx, byte)
	Opened =>
		if (is_space(byte))
			(ctx, None)
		else if (byte == '}' or byte == ']')
			({ depth: ctx.depth.minus_saturated(1), mode: Code }, One(byte))
		else {
			(next, emit) = code(ctx, byte)
			(next, Many(write(newline(ctx.depth), emit)))
		}
}

code : Ctx, U8 -> (Ctx, Emit)
code = |ctx, byte| match byte {
	'{' | '[' => ({ depth: ctx.depth + 1, mode: Opened }, One(byte))
	# saturate so stray closing brackets can't underflow
	'}' | ']' => {
		depth = ctx.depth.minus_saturated(1)
		({ depth, mode: Code }, Many(newline(depth).append(byte)))
	}
	',' => ({ ..ctx, mode: Code }, Many([','].concat(newline(ctx.depth))))
	':' => ({ ..ctx, mode: Code }, Many([':', ' ']))
	'"' => ({ ..ctx, mode: InStr }, One(byte))
	_ => ({ ..ctx, mode: Code }, One(byte))
}

is_space : U8 -> Bool
is_space = |byte| byte == ' ' or byte == '\n' or byte == '\r' or byte == '\t'

newline : U64 -> List(U8)
newline = |depth| ['\n'].concat(List.repeat(' ', depth * 2))

expect JsonPretty.reindent_str("{\"a\":[1,2],\"b\":{}}") == "{\n  \"a\": [\n    1,\n    2\n  ],\n  \"b\": {}\n}"
expect JsonPretty.reindent_str("[\"x,{\\\"y\\\":[]}\" , [ ]]") == "[\n  \"x,{\\\"y\\\":[]}\",\n  []\n]"
expect JsonPretty.reindent_str(" 42 ") == "42"
expect JsonPretty.reindent_str("]]") == "\n]\n]"
expect step({ depth: 1, mode: Code }, ',') == ({ depth: 1, mode: Code }, Many([',', '\n', ' ', ' ']))
expect step({ depth: 1, mode: InStr }, ' ') == ({ depth: 1, mode: InStr }, One(' '))
