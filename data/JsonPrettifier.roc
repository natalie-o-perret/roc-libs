## Re-indent JSON for humans, with tabs or a number of spaces per level.
JsonPrettifier :: [].{

	## One indentation level.
	Indent : [Tab, Spaces(U8)]

	## Re-indent JSON bytes without parsing or validating them, so any JSON works,
	## whatever its shape. Whitespace outside strings is dropped and replaced,
	## and empty objects and arrays stay on one line: `{}` and `[]`.
	## Invalid JSON is not rejected: it comes out re-indented as best effort.
	reindent : List(U8), Indent -> List(U8)
	reindent = |bytes, indent| {
		pad = match indent {
			Tab => { fill: '\t', width: 1 }
			Spaces(count) => { fill: ' ', width: count.to_u64() }
		}
		start = ({ depth: 0, mode: Code }, [])
		(_, out) = bytes.fold(
			start,
			|(ctx, emitted), byte| {
				(next, emit) = step(pad, ctx, byte)
				(next, write(emitted, emit))
			},
		)
		out
	}

	## Same as [reindent], for JSON already held in a `Str`.
	reindent_str : Str, Indent -> Str
	reindent_str = |json, indent| Str.from_utf8_lossy(reindent(Str.to_utf8(json), indent))
}

## Where we are in the JSON text. `Opened` is right after `{` or `[`,
## before we know if the container is empty.
Ctx : { depth : U64, mode : [Code, Opened, InStr, Escaped] }

## One indentation level: `width` copies of the `fill` byte.
Pad : { fill : U8, width : U64 }

## What a step outputs. `One` avoids allocating a list for the common case.
Emit : [None, One(U8), Many(List(U8))]

write : List(U8), Emit -> List(U8)
write = |out, emit| match emit {
	None => out
	One(byte) => out.append(byte)
	Many(bytes) => out.concat(bytes)
}

## Pure transition: the next context, and what to emit for this byte.
step : Pad, Ctx, U8 -> (Ctx, Emit)
step = |pad, ctx, byte| match ctx.mode {
	InStr => match byte {
		'\\' => ({ ..ctx, mode: Escaped }, One(byte))
		'"' => ({ ..ctx, mode: Code }, One(byte))
		_ => (ctx, One(byte))
	}
	Escaped => ({ ..ctx, mode: InStr }, One(byte))
	Code => if (is_space(byte)) (ctx, None) else code(pad, ctx, byte)
	Opened =>
		if (is_space(byte))
			(ctx, None)
		else if (byte == '}' or byte == ']')
			({ depth: ctx.depth.minus_saturated(1), mode: Code }, One(byte))
		else {
			(next, emit) = code(pad, ctx, byte)
			(next, Many(write(newline(pad, ctx.depth), emit)))
		}
}

code : Pad, Ctx, U8 -> (Ctx, Emit)
code = |pad, ctx, byte| match byte {
	'{' | '[' => ({ depth: ctx.depth + 1, mode: Opened }, One(byte))
	# saturate so stray closing brackets can't underflow
	'}' | ']' => {
		depth = ctx.depth.minus_saturated(1)
		({ depth, mode: Code }, Many(newline(pad, depth).append(byte)))
	}
	',' => ({ ..ctx, mode: Code }, Many([','].concat(newline(pad, ctx.depth))))
	':' => ({ ..ctx, mode: Code }, Many([':', ' ']))
	'"' => ({ ..ctx, mode: InStr }, One(byte))
	_ => ({ ..ctx, mode: Code }, One(byte))
}

is_space : U8 -> Bool
is_space = |byte| byte == ' ' or byte == '\n' or byte == '\r' or byte == '\t'

newline : Pad, U64 -> List(U8)
newline = |pad, depth| ['\n'].concat(List.repeat(pad.fill, depth * pad.width))

expect JsonPrettifier.reindent_str("{\"a\":[1,2],\"b\":{}}", Spaces(2)) == "{\n  \"a\": [\n    1,\n    2\n  ],\n  \"b\": {}\n}"
expect JsonPrettifier.reindent_str("{\"a\":[1]}", Tab) == "{\n\t\"a\": [\n\t\t1\n\t]\n}"
expect JsonPrettifier.reindent_str("{\"a\":[1]}", Spaces(4)) == "{\n    \"a\": [\n        1\n    ]\n}"
expect JsonPrettifier.reindent_str("[1,2]", Spaces(0)) == "[\n1,\n2\n]"
expect JsonPrettifier.reindent_str("[\"x,{\\\"y\\\":[]}\" , [ ]]", Spaces(2)) == "[\n  \"x,{\\\"y\\\":[]}\",\n  []\n]"
expect JsonPrettifier.reindent_str(" 42 ", Spaces(2)) == "42"
expect JsonPrettifier.reindent_str("]]", Spaces(2)) == "\n]\n]"
expect step({ fill: ' ', width: 2 }, { depth: 1, mode: Code }, ',') == ({ depth: 1, mode: Code }, Many([',', '\n', ' ', ' ']))
expect step({ fill: ' ', width: 2 }, { depth: 1, mode: InStr }, ' ') == ({ depth: 1, mode: InStr }, One(' '))
