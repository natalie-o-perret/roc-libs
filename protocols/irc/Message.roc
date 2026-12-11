## An IRC message: parse and format lines, with IRCv3 tags (RFC 1459, RFC 2812).
## The command is uppercased on parse. The last param is the trailing one.
Message := { tags : Dict(Str, Str), prefix : [NoPrefix, Prefix({ nick : Str, user : Str, host : Str })], command : Str, params : List(Str) }.{

	## `nick!user@host`, or just a server name in `nick`.
	Prefix : { nick : Str, user : Str, host : Str }

	is_eq : Message, Message -> Bool
	is_eq = |left, right|
		left.tags == right.tags and left.prefix == right.prefix and left.command == right.command and left.params == right.params

	ParseErr : [Empty, NoSpaceAfterTags, NoSpaceAfterPrefix, NoCommand]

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
split_tags : Str -> Try((Dict(Str, Str), Str), Message.ParseErr)
split_tags = |line|
	if (line.starts_with("@"))
		line.split_first(" ")
			.map_ok(|{ before, after }| (parse_tags(before.drop_prefix("@")), trim_spaces(after)))
			.map_err(|_| NoSpaceAfterTags)
	else
		Ok((Dict.empty(), line))

## `:prefix rest`, or no prefix at all.
split_prefix : Str -> Try(([NoPrefix, Prefix(Message.Prefix)], Str), Message.ParseErr)
split_prefix = |line|
	if (line.starts_with(":"))
		line.split_first(" ")
			.map_ok(|{ before, after }| (Prefix(parse_prefix(before.drop_prefix(":"))), trim_spaces(after)))
			.map_err(|_| NoSpaceAfterPrefix)
	else
		Ok((NoPrefix, line))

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

parse_prefix : Str -> Message.Prefix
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

format_prefix : Message.Prefix -> Str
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

server : Str -> [NoPrefix, Prefix(Message.Prefix)]
server = |name| Prefix({ nick: name, user: "", host: "" })

expect Message.parse("PING :irc.example.com") == Ok({ tags: Dict.empty(), prefix: NoPrefix, command: "PING", params: ["irc.example.com"] })
expect Message.parse(":nick!user@host PRIVMSG #channel :hello world\r\n") == Ok({ tags: Dict.empty(), prefix: Prefix({ nick: "nick", user: "user", host: "host" }), command: "PRIVMSG", params: ["#channel", "hello world"] })
expect Message.parse(":irc.example.com 001 nick :Welcome to the IRC network, nick!") == Ok({ tags: Dict.empty(), prefix: server("irc.example.com"), command: "001", params: ["nick", "Welcome to the IRC network, nick!"] })
expect Message.parse("@time=2024-01-01T00:00:00Z;msgid=abc :nick!u@h PRIVMSG #c :hey").map_ok(|msg| msg.tags) == Ok(Dict.from_list([("time", "2024-01-01T00:00:00Z"), ("msgid", "abc")]))
expect Message.parse("CAP * LS :sasl multi-prefix").map_ok(|msg| msg.params) == Ok(["*", "LS", "sasl multi-prefix"])
expect Message.parse("privmsg   #c   :x").map_ok(|msg| (msg.command, msg.params)) == Ok(("PRIVMSG", ["#c", "x"]))
expect Message.parse("\r\n") == Err(Empty)
expect Message.parse("@a=b") == Err(NoSpaceAfterTags)
expect Message.parse(":nick") == Err(NoSpaceAfterPrefix)
expect Message.parse(":nick ") == Err(NoCommand)
expect Message.parse("@tag=semi\\:space\\sback\\\\slash\\r\\nunknown\\qtrailing\\ PRIVMSG nick :hi").map_ok(|msg| msg.tags.get("tag")) == Ok(Ok("semi;space back\\slash\r\nunknownqtrailing"))

## Formatting then re-parsing gives the same message back.
roundtrip : Str -> Bool
roundtrip = |line| match Message.parse(line) {
	Ok(msg) => Message.parse(Message.format(msg)) == Ok(msg)
	Err(_) => False
}

expect roundtrip("PING :irc.example.com")
expect roundtrip(":nick!user@host PRIVMSG #channel :hello world")
expect roundtrip(":irc.example.com 001 nick :Welcome")
expect roundtrip("CAP * LS :sasl multi-prefix")
expect roundtrip(":nick!user PRIVMSG #c hi")
expect roundtrip("@a=x\\sy\\:z;flag PRIVMSG #c :")
expect Message.format({ tags: Dict.from_list([("+reply", "parent"), ("msgid", "child")]), prefix: NoPrefix, command: "PRIVMSG", params: ["nick", "hi"] }) == "@msgid=child;+reply=parent PRIVMSG nick hi"
expect Message.input_too_long("@${Str.repeat("a", 4094)} PING x").not()
expect Message.input_too_long("@${Str.repeat("a", 4095)} PING x")
expect Message.input_too_long(Str.repeat("a", 511))
expect Message.input_too_long("${Str.repeat("a", 510)}\r\n").not()
expect Message.parse("PING :irc.example.com").map_ok(Message.format) == Ok("PING irc.example.com")
expect Message.parse(":nick!user PRIVMSG #c :hi there").map_ok(Message.format) == Ok(":nick!user PRIVMSG #c :hi there")
