## IRC messages: parse and format lines, with IRCv3 tags (RFC 1459, RFC 2812).
Irc :: [].{

	## `nick!user@host`, or just a server name in `nick`.
	Prefix : { nick : Str, user : Str, host : Str }

	## The command is uppercased on parse. The last param is the trailing one.
	Message : { tags : Dict(Str, Str), prefix : [NoPrefix, Prefix(Prefix)], command : Str, params : List(Str) }

	ParseErr : [Empty, NoSpaceAfterTags, NoSpaceAfterPrefix, NoCommand]

	## One change from a MODE line, like the `+o nick` in `+o-v nick other`.
	ModeChange : { sign : [Add, Remove], mode : U8, arg : [NoArg, Arg(Str)] }

	## Parse one line. A trailing CR/LF is ignored.
	parse : Str -> Try(Message, ParseErr)
	parse = |raw| {
		line = strip_crlf(raw)
		(tags, after_tags) = (if (line == "") Err(Empty) else split_tags(line))?
		(prefix, rest) = split_prefix(after_tags)?
		match split_params(rest, []) {
			[] => Err(NoCommand)
			[command, .. as params] => Ok({ tags, prefix, command: command.with_ascii_uppercased(), params })
		}
	}

	## Format a message as a line, without CR/LF. Server tags come before
	## client-only `+` tags. The last param gets a `:` when it needs one.
	format : Message -> Str
	format = |msg| {
		entries = msg.tags.to_list()
		server_tags = entries.keep_if(|(key, _)| key.starts_with("+").not())
		client_tags = entries.keep_if(|(key, _)| key.starts_with("+"))
		tags =
			if (entries.is_empty())
				[]
			else
				["@${Str.join_with(server_tags.concat(client_tags).map(format_tag), ";")}"]
		prefix = match msg.prefix {
			NoPrefix => []
			Prefix(p) => [":${format_prefix(p)}"]
		}
		last = msg.params.len().minus_saturated(1)
		params = msg.params.map_with_index(
			|param, index|
				if (index == last and (param == "" or param.contains(" ") or param.contains(":")))
					":${param}"
				else
					param,
		)
		Str.join_with(tags.concat(prefix).append(msg.command).concat(params), " ")
	}

	## Split a mode string and its args into changes: `+o-v+b` with
	## `["nick", "other", "*!*@*"]` gives 3 changes, each with its arg.
	## Modes that take an arg (`o h v b e I q a k`, and `l` when added)
	## consume the next one. Missing args become `NoArg`.
	parse_modes : Str, List(Str) -> List(ModeChange)
	parse_modes = |modes, args| {
		(_, changes) = Str.to_utf8(modes).fold(
			({ sign: Add, args }, []),
			|(ctx, so_far), byte| {
				(next, emitted) = mode_step(ctx, byte)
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

	## The reverse of [parse_modes]: a mode string with a sign only where it
	## changes, and the args in order.
	format_modes : List(ModeChange) -> { modes : Str, args : List(Str) }
	format_modes = |changes| {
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

	## Whether a received line is over the limits: 4094 bytes of tag data,
	## and 510 bytes for the rest, without CR/LF.
	input_too_long : Str -> Bool
	input_too_long = |raw| {
		line = strip_crlf(raw)
		if (line.starts_with("@"))
			match line.split_first(" ") {
				Ok({ before, after }) => before.count_utf8_bytes() - 1 > 4094 or after.count_utf8_bytes() > 510
				Err(NotFound) => line.count_utf8_bytes() - 1 > 4094
			}
		else
			line.count_utf8_bytes() > 510
	}
}

## `@tags rest`, or no tags at all.
split_tags : Str -> Try((Dict(Str, Str), Str), Irc.ParseErr)
split_tags = |line|
	if (line.starts_with("@"))
		line.split_first(" ")
			.map_ok(|{ before, after }| (parse_tags(before.drop_prefix("@")), trim_spaces(after)))
			.map_err(|_| NoSpaceAfterTags)
	else
		Ok((Dict.empty(), line))

## `:prefix rest`, or no prefix at all.
split_prefix : Str -> Try(([NoPrefix, Prefix(Irc.Prefix)], Str), Irc.ParseErr)
split_prefix = |line|
	if (line.starts_with(":"))
		line.split_first(" ")
			.map_ok(|{ before, after }| (Prefix(parse_prefix(before.drop_prefix(":"))), trim_spaces(after)))
			.map_err(|_| NoSpaceAfterPrefix)
	else
		Ok((NoPrefix, line))

ModeCtx : { sign : [Add, Remove], args : List(Str) }

## Pure transition over one byte of a mode string.
mode_step : ModeCtx, U8 -> (ModeCtx, [Skip, Keep(Irc.ModeChange)])
mode_step = |ctx, byte| match byte {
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

## Words until a `:` param, which takes the rest of the line.
split_params : Str, List(Str) -> List(Str)
split_params = |rest, params|
	if (rest == "")
		params
	else if (rest.starts_with(":"))
		params.append(rest.drop_prefix(":"))
	else
		match rest.split_first(" ") {
			Ok({ before, after }) => split_params(trim_spaces(after), params.append(before))
			Err(NotFound) => params.append(rest)
		}

parse_prefix : Str -> Irc.Prefix
parse_prefix = |text| {
	(name, host) = match text.split_first("@") {
		Ok({ before, after }) => (before, after)
		Err(NotFound) => (text, "")
	}
	match name.split_first("!") {
		Ok({ before, after }) => { nick: before, user: after, host }
		Err(NotFound) => { nick: name, user: "", host }
	}
}

format_prefix : Irc.Prefix -> Str
format_prefix = |{ nick, user, host }| {
	with_user = if (user == "") nick else "${nick}!${user}"
	if (host == "") with_user else "${with_user}@${host}"
}

parse_tags : Str -> Dict(Str, Str)
parse_tags = |text| Dict.from_list(text.split_on(";").keep_if(|part| part != "").map(parse_tag))

parse_tag : Str -> (Str, Str)
parse_tag = |part| match part.split_first("=") {
	Ok({ before, after }) => (before, unescape(after))
	Err(NotFound) => (part, "")
}

format_tag : (Str, Str) -> Str
format_tag = |(key, value)| if (value == "") key else "${key}=${escape(value)}"

escape : Str -> Str
escape = |value| Str.from_utf8_lossy(Str.to_utf8(value).join_map(escape_byte))

escape_byte : U8 -> List(U8)
escape_byte = |byte| match byte {
	';' => ['\\', ':']
	' ' => ['\\', 's']
	'\\' => ['\\', '\\']
	'\r' => ['\\', 'r']
	'\n' => ['\\', 'n']
	_ => [byte]
}

## A fold over the bytes: after a `\`, the next byte is decoded. A lone
## trailing `\` is dropped, and an unknown escape keeps just the byte.
unescape : Str -> Str
unescape = |value| {
	(_, out) = Str.to_utf8(value).fold(
		(Plain, []),
		|(mode, decoded), byte| {
			(next, kept) = unescape_step(mode, byte)
			(
				next,
				match kept {
					Skip => decoded
					Keep(char) => decoded.append(char)
				},
			)
		},
	)
	Str.from_utf8_lossy(out)
}

unescape_step : [Plain, Escaped], U8 -> ([Plain, Escaped], [Skip, Keep(U8)])
unescape_step = |mode, byte| match mode {
	Plain => if (byte == '\\') (Escaped, Skip) else (Plain, Keep(byte))
	Escaped =>
		(
			Plain,
			Keep(
				match byte {
					':' => ';'
					's' => ' '
					'r' => '\r'
					'n' => '\n'
					_ => byte
				},
			),
		)
}

trim_spaces : Str -> Str
trim_spaces = |text| if (text.starts_with(" ")) trim_spaces(text.drop_prefix(" ")) else text

strip_crlf : Str -> Str
strip_crlf = |text|
	if (text.ends_with("\r"))
		strip_crlf(text.drop_suffix("\r"))
	else if (text.ends_with("\n"))
		strip_crlf(text.drop_suffix("\n"))
	else
		text

server : Str -> [NoPrefix, Prefix(Irc.Prefix)]
server = |name| Prefix({ nick: name, user: "", host: "" })

expect Irc.parse("PING :irc.example.com") == Ok({ tags: Dict.empty(), prefix: NoPrefix, command: "PING", params: ["irc.example.com"] })
expect Irc.parse(":nick!user@host PRIVMSG #channel :hello world\r\n") == Ok({ tags: Dict.empty(), prefix: Prefix({ nick: "nick", user: "user", host: "host" }), command: "PRIVMSG", params: ["#channel", "hello world"] })
expect Irc.parse(":irc.example.com 001 nick :Welcome to the IRC network, nick!") == Ok({ tags: Dict.empty(), prefix: server("irc.example.com"), command: "001", params: ["nick", "Welcome to the IRC network, nick!"] })
expect Irc.parse("@time=2024-01-01T00:00:00Z;msgid=abc :nick!u@h PRIVMSG #c :hey").map_ok(|msg| msg.tags) == Ok(Dict.from_list([("time", "2024-01-01T00:00:00Z"), ("msgid", "abc")]))
expect Irc.parse("CAP * LS :sasl multi-prefix").map_ok(|msg| msg.params) == Ok(["*", "LS", "sasl multi-prefix"])
expect Irc.parse("privmsg   #c   :x").map_ok(|msg| (msg.command, msg.params)) == Ok(("PRIVMSG", ["#c", "x"]))
expect Irc.parse("\r\n") == Err(Empty)
expect Irc.parse("@a=b") == Err(NoSpaceAfterTags)
expect Irc.parse(":nick") == Err(NoSpaceAfterPrefix)
expect Irc.parse(":nick ") == Err(NoCommand)
expect Irc.parse("@tag=semi\\:space\\sback\\\\slash\\r\\nunknown\\qtrailing\\ PRIVMSG nick :hi").map_ok(|msg| msg.tags.get("tag")) == Ok(Ok("semi;space back\\slash\r\nunknownqtrailing"))

## Formatting then re-parsing gives the same message back.
roundtrip : Str -> Bool
roundtrip = |line| match Irc.parse(line) {
	Ok(msg) => Irc.parse(Irc.format(msg)) == Ok(msg)
	Err(_) => False
}

expect roundtrip("PING :irc.example.com")
expect roundtrip(":nick!user@host PRIVMSG #channel :hello world")
expect roundtrip(":irc.example.com 001 nick :Welcome")
expect roundtrip("CAP * LS :sasl multi-prefix")
expect roundtrip(":nick!user PRIVMSG #c hi")
expect roundtrip("@a=x\\sy\\:z;flag PRIVMSG #c :")
expect Irc.format({ tags: Dict.from_list([("+reply", "parent"), ("msgid", "child")]), prefix: NoPrefix, command: "PRIVMSG", params: ["nick", "hi"] }) == "@msgid=child;+reply=parent PRIVMSG nick hi"
expect Irc.input_too_long("@${Str.repeat("a", 4094)} PING x").not()
expect Irc.input_too_long("@${Str.repeat("a", 4095)} PING x")
expect Irc.input_too_long(Str.repeat("a", 511))
expect Irc.input_too_long("${Str.repeat("a", 510)}\r\n").not()
expect Irc.parse("PING :irc.example.com").map_ok(Irc.format) == Ok("PING irc.example.com")
expect Irc.parse(":nick!user PRIVMSG #c :hi there").map_ok(Irc.format) == Ok(":nick!user PRIVMSG #c :hi there")
expect Irc.parse_modes("+o-v+b", ["nick", "other", "*!*@*"]) == [{ sign: Add, mode: 'o', arg: Arg("nick") }, { sign: Remove, mode: 'v', arg: Arg("other") }, { sign: Add, mode: 'b', arg: Arg("*!*@*") }]
expect Irc.parse_modes("+l-l", ["10"]) == [{ sign: Add, mode: 'l', arg: Arg("10") }, { sign: Remove, mode: 'l', arg: NoArg }]
expect Irc.parse_modes("+nt", []) == [{ sign: Add, mode: 'n', arg: NoArg }, { sign: Add, mode: 't', arg: NoArg }]
expect Irc.parse_modes("+oo", ["nick"]) == [{ sign: Add, mode: 'o', arg: Arg("nick") }, { sign: Add, mode: 'o', arg: NoArg }]
expect Irc.parse_modes("i", []) == [{ sign: Add, mode: 'i', arg: NoArg }]
expect Irc.format_modes(Irc.parse_modes("+o-v+b", ["nick", "other", "*!*@*"])) == { modes: "+o-v+b", args: ["nick", "other", "*!*@*"] }
expect Irc.format_modes(Irc.parse_modes("+nt-k", ["key"])) == { modes: "+nt-k", args: ["key"] }
expect Irc.format_modes([]) == { modes: "", args: [] }
