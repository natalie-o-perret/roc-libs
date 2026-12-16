import Wire

SmtpReply :: [].{
	Reply : { code : U16, lines : List(Str) }
	Err : [Incomplete, InvalidLine, LineTooLong, InvalidReply, TooLarge]
	read : List(U8) -> Try({ reply : Reply, rest : List(U8) }, Err)
	read = |buffer| {
		part = Wire.read(buffer, 512)?
		first = split(part.line)?
		if first.last {
			return Ok({ reply: { code: first.code, lines: [first.text] }, rest: part.rest })
		}
		more(part.rest, first.code, [first.text])
	}
}

more = |buffer, code, lines| {
	if lines.len() >= 128 {
		return Err(TooLarge)
	}
	part = Wire.read(buffer, 512)?
	parsed = split(part.line)?
	if parsed.code != code {
		return Err(InvalidReply)
	}
	if parsed.last {
		return Ok({ reply: { code, lines: lines.append(parsed.text) }, rest: part.rest })
	}
	more(part.rest, code, lines.append(parsed.text))
}

split = |line| {
	(digits, tail) = match line {
		[a, b, c, .. as rest] => ([a, b, c], rest)
		_ => return Err(InvalidReply)
	}
	if !digits.all(|byte| byte >= '0' and byte <= '9') {
		return Err(InvalidReply)
	}
	code = U16.from_str(Str.from_utf8_lossy(digits)).map_err(|_| InvalidReply)?
	if code < 200 or code >= 600 {
		return Err(InvalidReply)
	}
	(last, bytes) = match tail {
		[] => (True, [])
		[' ', .. as rest] => (True, rest)
		['-', .. as rest] => (False, rest)
		_ => return Err(InvalidReply)
	}
	text = Wire.text(bytes)?
	Ok({ code, last, text })
}

expect SmtpReply.read("220 mail.example Ready\r\n".to_utf8()) == Ok({ reply: { code: 220, lines: ["mail.example Ready"] }, rest: [] })
expect SmtpReply.read("250-hello\r\n250 SIZE 1000\r\n221 bye\r\n".to_utf8()) == Ok({ reply: { code: 250, lines: ["hello", "SIZE 1000"] }, rest: "221 bye\r\n".to_utf8() })
expect SmtpReply.read("250\r\n".to_utf8()) == Ok({ reply: { code: 250, lines: [""] }, rest: [] })
expect SmtpReply.read("250-one\r\n".to_utf8()) == Err(Incomplete)
expect SmtpReply.read("250-one\r\n550 no\r\n".to_utf8()) == Err(InvalidReply)
expect SmtpReply.read("250-one\r\nfeature\r\n".to_utf8()) == Err(InvalidReply)
expect SmtpReply.read("199 no\r\n".to_utf8()) == Err(InvalidReply)
expect SmtpReply.read(Str.repeat("250-more\r\n", 129).to_utf8()) == Err(TooLarge)
