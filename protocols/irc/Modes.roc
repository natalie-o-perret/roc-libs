## MODE changes, like `+o-v nick other`.
Modes :: [].{
	Change : { sign : [Add, Remove], mode : U8, arg : [NoArg, Arg(Str)] }

	parse : Str, List(Str) -> List(Change)
	parse = |modes, args| {
		(_, changes) = Str.to_utf8(modes).fold(
			({ sign: Add, args }, []),
			|(ctx, so_far), byte| {
				(next, emitted) = step(ctx, byte)
				(
					next,
					match emitted {
						Skip => so_far
						Keep(change) => so_far.append(change)
					},
				)
			},
		)
		changes
	}

	format : List(Change) -> { modes : Str, args : List(Str) }
	format = |changes| {
		bytes = changes.map_with_index(
			|change, index| {
				sign_changed = if (index == 0) True else changes.get(index - 1).map_ok(|previous| previous.sign != change.sign).ok_or(True)
				if (sign_changed) [sign_byte(change.sign), change.mode] else [change.mode]
			},
		)
		args = changes.join_map(
			|change| match change.arg {
				Arg(arg) => [arg]
				NoArg => []
			},
		)
		{ modes: Str.from_utf8_lossy(bytes.join()), args }
	}
}

Ctx : { sign : [Add, Remove], args : List(Str) }

## Pure transition over one byte of a mode string.
step : Ctx, U8 -> (Ctx, [Skip, Keep(Modes.Change)])
step = |ctx, byte| match byte {
	'+' => ({ ..ctx, sign: Add }, Skip)
	'-' => ({ ..ctx, sign: Remove }, Skip)
	_ =>
		match (needs_arg(byte, ctx.sign), ctx.args) {
			(True, [arg, .. as rest]) => ({ ..ctx, args: rest }, Keep({ sign: ctx.sign, mode: byte, arg: Arg(arg) }))
			_ => (ctx, Keep({ sign: ctx.sign, mode: byte, arg: NoArg }))
		}
}

needs_arg : U8, [Add, Remove] -> Bool
needs_arg = |mode, sign| match mode {
	'o' | 'O' | 'h' | 'v' | 'b' | 'e' | 'I' | 'q' | 'a' | 'k' => True
	'l' => sign == Add
	_ => False
}

sign_byte : [Add, Remove] -> U8
sign_byte = |sign| match sign {
	Add => '+'
	Remove => '-'
}

expect Modes.parse("+o-v+b", ["nick", "other", "*!*@*"]) == [{ sign: Add, mode: 'o', arg: Arg("nick") }, { sign: Remove, mode: 'v', arg: Arg("other") }, { sign: Add, mode: 'b', arg: Arg("*!*@*") }]
expect Modes.parse("+l-l", ["10"]) == [{ sign: Add, mode: 'l', arg: Arg("10") }, { sign: Remove, mode: 'l', arg: NoArg }]
expect Modes.parse("+nt", []) == [{ sign: Add, mode: 'n', arg: NoArg }, { sign: Add, mode: 't', arg: NoArg }]
expect Modes.parse("+oo", ["nick"]) == [{ sign: Add, mode: 'o', arg: Arg("nick") }, { sign: Add, mode: 'o', arg: NoArg }]
expect Modes.parse("i", []) == [{ sign: Add, mode: 'i', arg: NoArg }]
expect Modes.format(Modes.parse("+o-v+b", ["nick", "other", "*!*@*"])) == { modes: "+o-v+b", args: ["nick", "other", "*!*@*"] }
expect Modes.format(Modes.parse("+nt-k", ["key"])) == { modes: "+nt-k", args: ["key"] }
expect Modes.format([]) == { modes: "", args: [] }
