## Where the data connection goes: PASV / EPSV replies (RFC 959, RFC 2428)
## from the server, PORT / EPRT args from the client.
import Reply

Passive :: [].{

	## `227 Entering Passive Mode (10,0,0,1,156,64)`. The parentheses are
	## optional, since RFC 1123 asks clients to cope without them.
	parse_pasv : Reply -> Try({ host : Str, port : U16 }, [WrongCode(U16), Malformed])
	parse_pasv = |reply| {
		text = expect_code(reply, 227)?
		inner = between_parens(text).ok_or(text.split_on(" ").last().ok_or(""))
		match inner.split_on(",").map(|part| part.trim()).map_try(U8.from_str) {
			Ok([first, second, third, fourth, high, low]) => Ok({ host: Str.join_with([first, second, third, fourth].map(U8.to_str), "."), port: high.to_u16() * 256 + low.to_u16() })
			_ => Err(Malformed)
		}
	}

	## `229 Entering Extended Passive Mode (|||6446|)`: just the port, on the
	## same host as the control connection.
	parse_epsv : Reply -> Try(U16, [WrongCode(U16), Malformed])
	parse_epsv = |reply| {
		text = expect_code(reply, 229)?
		match between_parens(text).map_ok(|inner| inner.split_on("|")) {
			Ok(["", "", _, port, ""]) | Ok(["", "", port, ""]) => U16.from_str(port).map_err(|_| Malformed)
			_ => Err(Malformed)
		}
	}

	## The PORT arg for an IPv4 address: `10,0,0,1,156,64`.
	format_port : Str, U16 -> Try(Str, [NotIpv4])
	format_port = |host, port| match host.split_on(".").map_try(U8.from_str) {
		Ok([first, second, third, fourth]) => Ok(Str.join_with([first, second, third, fourth, (port // 256).to_u8_wrap(), (port % 256).to_u8_wrap()].map(U8.to_str), ","))
		_ => Err(NotIpv4)
	}

	## The EPRT arg, `|1|10.0.0.1|40000|` or `|2|::1|40000|` for IPv6.
	format_eprt : Str, U16 -> Str
	format_eprt = |host, port| "|${if (host.contains(":")) "2" else "1"}|${host}|${port.to_str()}|"
}

## The last line's text, when the reply has the code a command expects.
expect_code : Reply, U16 -> Try(Str, [WrongCode(U16), Malformed])
expect_code = |reply, code| match reply.code == code {
	True => Ok(reply.lines.last().ok_or(""))
	False => Err(WrongCode(reply.code))
}

between_parens : Str -> Try(Str, [NoParens])
between_parens = |text| match text.split_first("(") {
	Ok(parts) => parts.after.split_first(")").map_ok(|inner| inner.before).map_err(|_| NoParens)
	Err(NotFound) => Err(NoParens)
}

reply_of = |code, text| { code, lines: [text] }

expect Passive.parse_pasv(reply_of(227, "Entering Passive Mode (10,0,0,1,156,64)")) == Ok({ host: "10.0.0.1", port: 40000 })
expect Passive.parse_pasv(reply_of(227, "Entering Passive Mode 192,168,1,2,4,1")) == Ok({ host: "192.168.1.2", port: 1025 })
expect [Passive.parse_pasv(reply_of(200, "x")), Passive.parse_pasv(reply_of(227, "(1,2,3)"))] == [Err(WrongCode(200)), Err(Malformed)]
expect Passive.parse_epsv(reply_of(229, "Entering Extended Passive Mode (|||6446|)")) == Ok(6446)
expect [Passive.parse_epsv(reply_of(229, "(|1|6446|)")), Passive.parse_epsv(reply_of(229, "no parens"))] == [Err(Malformed), Err(Malformed)]
expect [Passive.format_port("10.0.0.1", 40000), Passive.format_port("::1", 1)] == [Ok("10,0,0,1,156,64"), Err(NotIpv4)]
expect [Passive.format_eprt("10.0.0.1", 40000), Passive.format_eprt("::1", 40000)] == ["|1|10.0.0.1|40000|", "|2|::1|40000|"]
