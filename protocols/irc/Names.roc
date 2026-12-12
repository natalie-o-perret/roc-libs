## RFC 1459 names and case mapping, shared by session state machines.
Names :: [].{
	key : Str -> Str
	key = |name| Str.from_utf8_lossy(
		Str.to_utf8(name.with_ascii_lowercased()).map(
			|byte| match byte {
				'[' => '{'
				']' => '}'
				'\\' => '|'
				'^' => '~'
				_ => byte
			},
		),
	)

	nick : Str -> Bool
	nick = |text| match Str.to_utf8(text) {
		[first, .. as rest] => initial(first) and rest.all(|byte| initial(byte) or (byte >= '0' and byte <= '9') or byte == '-')
		[] => False
	}

	channel : Str -> Bool
	channel = |text| text.count_utf8_bytes() > 1
		and ["#", "&", "+", "!"].any(|prefix| text.starts_with(prefix))
		and !Str.to_utf8(text).any(|byte| [0, 7, 10, 13, 32, ',', ':'].contains(byte))
}

initial : U8 -> Bool
initial = |byte| (byte >= 'a' and byte <= 'z')
	or (byte >= 'A' and byte <= 'Z')
	or (byte >= '[' and byte <= '`')
	or (byte >= '{' and byte <= '}')

expect Names.key("NiCK[\\^]") == "nick{|~}"
expect Names.key("É") == "É"
expect ["nick", "[n]", "a-01", "_n", "`n", "{n}"].all(Names.nick)
expect ["", "1nick", "-nick", "a b", "a:b", "a!b", "é", "a\r\n"].all(|text| !Names.nick(text))
expect ["#roc", "&local", "+modeless", "!safe", "#é"].all(Names.channel)
expect ["0", "#", "nick", "#one,#two", "#bad name", "#bad:token", "#bad\u(0007)"].all(|text| !Names.channel(text))
