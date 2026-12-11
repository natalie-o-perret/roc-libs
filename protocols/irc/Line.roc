## One IRC line: `@tags :source COMMAND params :trailing`.
import Source
import Tags
import Text

Line :: [].{
	Prefix : { nick : Str, user : Str, host : Str }
	Message : { tags : Dict(Str, Str), prefix : [NoPrefix, Prefix(Prefix)], command : Str, params : List(Str) }
	ParseErr : [Empty, NoSpaceAfterTags, NoSpaceAfterPrefix, NoCommand]

	parse : Str -> Try(Message, ParseErr)
	parse = |raw| {
		line = Text.strip_crlf(raw)
		(tags, after_tags) = (if (line == "") Err(Empty) else split_tags(line))?
		(prefix, rest) = split_prefix(after_tags)?
		match split_params(rest, []) {
			[] => Err(NoCommand)
			[command, .. as params] => Ok({ tags, prefix, command: command.with_ascii_uppercased(), params })
		}
	}

	format : Message -> Str
	format = |msg| {
		tags = if (msg.tags.is_empty()) [] else ["@${Tags.format(msg.tags)}"]
		prefix = match msg.prefix {
			NoPrefix => []
			Prefix(source) => [":${Source.format(source)}"]
		}
		last = msg.params.len().minus_saturated(1)
		params = msg.params.map_with_index(|param, index| if (index == last and needs_colon(param)) ":${param}" else param)
		Str.join_with(tags.concat(prefix).append(msg.command).concat(params), " ")
	}
}

needs_colon : Str -> Bool
needs_colon = |param| param == "" or param.contains(" ") or param.contains(":")

split_tags : Str -> Try((Dict(Str, Str), Str), Line.ParseErr)
split_tags = |line|
	if (line.starts_with("@"))
		line.split_first(" ")
			.map_ok(|{ before, after }| (Tags.parse(before.drop_prefix("@")), Text.trim_spaces(after)))
			.map_err(|_| NoSpaceAfterTags)
	else
		Ok((Dict.empty(), line))

split_prefix : Str -> Try(([NoPrefix, Prefix(Line.Prefix)], Str), Line.ParseErr)
split_prefix = |line|
	if (line.starts_with(":"))
		line.split_first(" ")
			.map_ok(|{ before, after }| (Prefix(Source.parse(before.drop_prefix(":"))), Text.trim_spaces(after)))
			.map_err(|_| NoSpaceAfterPrefix)
	else
		Ok((NoPrefix, line))

## Words until a `:` param, which takes the rest of the line.
split_params : Str, List(Str) -> List(Str)
split_params = |rest, params| match Str.to_utf8(rest).first() {
	Err(ListWasEmpty) => params
	Ok(':') => params.append(rest.drop_prefix(":"))
	Ok(_) =>
		match rest.split_first(" ") {
			Ok({ before, after }) => split_params(Text.trim_spaces(after), params.append(before))
			Err(NotFound) => params.append(rest)
		}
}

roundtrip : Str -> Bool
roundtrip = |line| match Line.parse(line) {
	Ok(msg) => Line.parse(Line.format(msg)) == Ok(msg)
	Err(_) => False
}

expect Line.parse("PING :irc.example.com") == Ok({ tags: Dict.empty(), prefix: NoPrefix, command: "PING", params: ["irc.example.com"] })
expect Line.parse(":nick!user@host PRIVMSG #channel :hello world\r\n") == Ok({ tags: Dict.empty(), prefix: Prefix({ nick: "nick", user: "user", host: "host" }), command: "PRIVMSG", params: ["#channel", "hello world"] })
expect Line.parse(":irc.example.com 001 nick :Welcome, nick!").map_ok(|msg| (msg.prefix, msg.command)) == Ok((Prefix({ nick: "irc.example.com", user: "", host: "" }), "001"))
expect Line.parse("@time=2024;msgid=abc :n!u@h PRIVMSG #c :hey").map_ok(|msg| msg.tags) == Ok(Dict.from_list([("time", "2024"), ("msgid", "abc")]))
expect Line.parse("CAP * LS :sasl multi-prefix").map_ok(|msg| msg.params) == Ok(["*", "LS", "sasl multi-prefix"])
expect Line.parse("privmsg   #c   :x").map_ok(|msg| (msg.command, msg.params)) == Ok(("PRIVMSG", ["#c", "x"]))
expect Line.parse("\r\n") == Err(Empty)
expect Line.parse("@a=b") == Err(NoSpaceAfterTags)
expect Line.parse(":nick") == Err(NoSpaceAfterPrefix)
expect Line.parse(":nick ") == Err(NoCommand)
expect Line.parse("PING :irc.example.com").map_ok(Line.format) == Ok("PING irc.example.com")
expect Line.parse(":nick!user PRIVMSG #c :hi there").map_ok(Line.format) == Ok(":nick!user PRIVMSG #c :hi there")
expect roundtrip(":nick!user@host PRIVMSG #channel :hello world")
expect roundtrip("CAP * LS :sasl multi-prefix")
expect roundtrip("@a=x\\sy\\:z;flag PRIVMSG #c :")
