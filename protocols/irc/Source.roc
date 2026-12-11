## The source of a message, `nick!user@host`, or just a server name.
Source :: [].{

	parse : Str -> { nick : Str, user : Str, host : Str }
	parse = |text| {
		(name, host) = match text.split_first("@") {
			Ok({ before, after }) => (before, after)
			Err(NotFound) => (text, "")
		}
		match name.split_first("!") {
			Ok({ before, after }) => { nick: before, user: after, host }
			Err(NotFound) => { nick: name, user: "", host }
		}
	}

	format : { nick : Str, user : Str, host : Str } -> Str
	format = |{ nick, user, host }| {
		with_user = if (user == "") nick else "${nick}!${user}"
		if (host == "") with_user else "${with_user}@${host}"
	}
}

expect Source.parse("nick!user@host") == { nick: "nick", user: "user", host: "host" }
expect Source.parse("irc.example.com") == { nick: "irc.example.com", user: "", host: "" }
expect Source.parse("nick@host") == { nick: "nick", user: "", host: "host" }
expect Source.format({ nick: "nick", user: "user", host: "" }) == "nick!user"
expect Source.format(Source.parse("nick!user@host")) == "nick!user@host"
