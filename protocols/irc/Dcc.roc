## DCC SEND offers, and RESUME / ACCEPT: the args of a `DCC` CTCP.
Dcc :: [].{

	## `mode` is `Passive(token)` for reverse DCC, where the receiver listens.
	Offer : { filename : Str, host : Str, port : U16, size : U64, mode : [Active, Passive(U32)] }

	## `file.txt 3232235777 1234 102400`: the IPv4 address as a number, or an
	## address as text. Port 0, or a 5th token, means passive. Filenames with
	## spaces come quoted.
	parse_send : Str -> Try(Offer, [Malformed, InvalidHost(Str), InvalidPort(Str)])
	parse_send = |args| {
		(filename, rest) = split_filename(args)?
		match rest.split_on(" ").keep_if(|word| word != "") {
			[host_text, port_text, .. as extra] => {
				host = host_of(host_text)?
				port = U16.from_str(port_text).map_err(|_| InvalidPort(port_text))?
				size = extra.first().map_ok(|text| U64.from_str(text).ok_or(0)).ok_or(0)
				mode = match (extra, port) {
					([_, token, ..], _) => Passive(U32.from_str(token).ok_or(0))
					(_, 0) => Passive(0)
					_ => Active
				}
				Ok({ filename, host, port, size, mode })
			}
			_ => Err(Malformed)
		}
	}

	format_send : Offer -> Str
	format_send = |offer| {
		base = "SEND ${quoted(offer.filename)} ${numeric_host(offer.host)} ${offer.port.to_str()} ${offer.size.to_str()}"
		match offer.mode {
			Passive(token) if token != 0 => "${base} ${token.to_str()}"
			_ => base
		}
	}

	format_resume : Str, U16, U64 -> Str
	format_resume = |filename, port, position| "RESUME ${quoted(filename)} ${port.to_str()} ${position.to_str()}"

	format_accept : Str, U16, U64 -> Str
	format_accept = |filename, port, position| "ACCEPT ${quoted(filename)} ${port.to_str()} ${position.to_str()}"
}

split_filename : Str -> Try((Str, Str), [Malformed])
split_filename = |args| match args.starts_with("\"") {
	True => args.drop_prefix("\"")
		.split_first("\"")
		.map_ok(|{ before, after }| (before, after))
		.map_err(|_| Malformed)
	False => args.split_first(" ")
		.map_ok(|{ before, after }| (before, after))
		.map_err(|_| Malformed)
}

quoted : Str -> Str
quoted = |filename| if (filename.contains(" ")) "\"${filename}\"" else filename

## A number is an IPv4 address. Dotted IPv4 and IPv6 text pass as they are.
## shortcut: IPv6 text isn't checked beyond its `:`, parse it fully if a peer abuses it.
host_of : Str -> Try(Str, [InvalidHost(Str)])
host_of = |text| match (U32.from_str(text), ipv4_number(text), text.contains(":")) {
	(Ok(number), _, _) => Ok(Str.join_with([24, 16, 8, 0].map(|shift| number.shr_zf_wrap(shift).bitwise_and(255).to_str()), "."))
	(_, Ok(_), _) | (_, _, True) => Ok(text)
	_ => Err(InvalidHost(text))
}

numeric_host : Str -> Str
numeric_host = |host| ipv4_number(host).map_ok(U32.to_str).ok_or(host)

ipv4_number : Str -> Try(U32, [NotIpv4])
ipv4_number = |text| match text.split_on(".").map_try(U8.from_str) {
	Ok([first, second, third, fourth]) => Ok([first, second, third, fourth].fold(0.U32, |acc, part| acc.shl_wrap(8).bitwise_or(part.to_u32())))
	_ => Err(NotIpv4)
}

expect Dcc.parse_send("file.txt 3232235777 1234 102400") == Ok({ filename: "file.txt", host: "192.168.1.1", port: 1234, size: 102400, mode: Active })
expect Dcc.parse_send("file.mkv 2130706433 0 500000 42") == Ok({ filename: "file.mkv", host: "127.0.0.1", port: 0, size: 500000, mode: Passive(42) })
expect Dcc.parse_send("\"my file.txt\" 3232235777 1234 10").map_ok(|offer| offer.filename) == Ok("my file.txt")
expect Dcc.parse_send("f 2001:db8::1 5000").map_ok(|offer| (offer.host, offer.size)) == Ok(("2001:db8::1", 0))
expect [Dcc.parse_send("file.txt"), Dcc.parse_send("f x 1"), Dcc.parse_send("f 1 99999")] == [Err(Malformed), Err(InvalidHost("x")), Err(InvalidPort("99999"))]
expect ["file.txt 3232235777 1234 102400", "file.mkv 2130706433 0 500000 42"].all(|args| Dcc.parse_send(args).map_ok(Dcc.format_send) == Ok("SEND ${args}"))
expect Dcc.format_send({ filename: "my file.txt", host: "10.0.0.1", port: 1, size: 2, mode: Active }) == "SEND \"my file.txt\" 167772161 1 2"
expect [Dcc.format_resume("f.txt", 1234, 500), Dcc.format_accept("f.txt", 1234, 500)] == ["RESUME f.txt 1234 500", "ACCEPT f.txt 1234 500"]
