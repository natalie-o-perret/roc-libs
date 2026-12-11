## IRCv3 message tags: `key=value;flag`, with escaped values.
Tags :: [].{

	parse : Str -> Dict(Str, Str)
	parse = |text| Dict.from_list(text.split_on(";").keep_if(|part| part != "").map(parse_tag))

	## Server tags first, then client-only `+` tags, each in insertion order.
	format : Dict(Str, Str) -> Str
	format = |tags| {
		entries = tags.to_list()
		server_tags = entries.keep_if(|(key, _)| key.starts_with("+").not())
		client_tags = entries.keep_if(|(key, _)| key.starts_with("+"))
		Str.join_with(server_tags.concat(client_tags).map(format_tag), ";")
	}
}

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
	Escaped => (Plain, Keep(unescaped(byte)))
}

unescaped : U8 -> U8
unescaped = |byte| match byte {
	':' => ';'
	's' => ' '
	'r' => '\r'
	'n' => '\n'
	_ => byte
}

expect Tags.parse("time=2024;msgid=abc") == Dict.from_list([("time", "2024"), ("msgid", "abc")])
expect Tags.parse("flag;;a=") == Dict.from_list([("flag", ""), ("a", "")])
expect Tags.parse("tag=semi\\:space\\sback\\\\slash\\r\\nunknown\\qtrailing\\").get("tag") == Ok("semi;space back\\slash\r\nunknownqtrailing")
expect Tags.format(Dict.from_list([("+reply", "parent"), ("msgid", "child")])) == "msgid=child;+reply=parent"
expect Tags.format(Dict.from_list([("a", "x y;z"), ("flag", "")])) == "a=x\\sy\\:z;flag"
expect Tags.parse(Tags.format(Dict.from_list([("a", "x\\y\r\n")]))) == Dict.from_list([("a", "x\\y\r\n")])
