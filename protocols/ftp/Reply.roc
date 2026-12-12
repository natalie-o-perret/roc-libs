## FTP replies (RFC 959): `200 text`, or a multi-line `211-...` up to `211 text`.
Reply := { code : U16, lines : List(Str) }.{

	## The 1st whole reply in `buffer` and the bytes after it. Lines between
	## the 1st and the last of a multi-line reply can be any text, like
	## FEAT's ` UTF8`, with a `211-` prefix dropped when it's there.
	read : List(U8) -> Try({ reply : Reply, rest : List(U8) }, [Incomplete, Malformed(Str)])
	read = |buffer| {
		(first, after) = line_at(buffer)?
		match split(first) {
			Ok((code, ' ', text)) => Ok({ reply: { code, lines: [text] }, rest: after })
			Ok((code, _, text)) => more(after, code, [text])
			Err(NotAReplyLine) => Err(Malformed(first))
		}
	}

	format : Reply -> Str
	format = |reply| {
		last = reply.lines.len().minus_saturated(1)
		lines = reply.lines.map_with_index(
			|text, index| {
				separator = if (index == last) " " else "-"
				"${reply.code.to_str()}${separator}${text}\r\n"
			},
		)
		Str.join_with(lines, "")
	}

	## RFC 959's 5 classes, from the 1st digit.
	kind : Reply -> [Preliminary, Completion, Intermediate, TransientError, PermanentError, Unknown]
	kind = |reply| match reply.code // 100 {
		1 => Preliminary
		2 => Completion
		3 => Intermediate
		4 => TransientError
		5 => PermanentError
		_ => Unknown
	}

	is_eq : Reply, Reply -> Bool
	is_eq = |left, right| left.code == right.code and left.lines == right.lines
}

more : List(U8), U16, List(Str) -> Try({ reply : Reply, rest : List(U8) }, [Incomplete, Malformed(Str)])
more = |buffer, code, lines| {
	(line, after) = line_at(buffer)?
	match split(line) {
		Ok((same, ' ', text)) if same == code => Ok({ reply: { code, lines: lines.append(text) }, rest: after })
		Ok((same, '-', text)) if same == code => more(after, code, lines.append(text))
		_ => more(after, code, lines.append(line))
	}
}

## The line before the 1st `\n`, without its `\r`, and what follows.
line_at : List(U8) -> Try((Str, List(U8)), [Incomplete, Malformed(Str)])
line_at = |buffer| match buffer.find_first_index(|byte| byte == '\n') {
	Ok(end) => Ok((Str.from_utf8_lossy(buffer.take_first(end)).drop_suffix("\r"), buffer.drop_first(end + 1)))
	Err(NotFound) => Err(Incomplete)
}

split : Str -> Try((U16, U8, Str), [NotAReplyLine])
split = |line| match Str.to_utf8(line) {
	[hundreds, tens, units, separator, .. as text] if separator == ' ' or separator == '-' => {
		code = code_of([hundreds, tens, units])?
		Ok((code, separator, Str.from_utf8_lossy(text)))
	}
	[hundreds, tens, units] => code_of([hundreds, tens, units]).map_ok(|code| (code, ' ', ""))
	_ => Err(NotAReplyLine)
}

code_of : List(U8) -> Try(U16, [NotAReplyLine])
code_of = |digits| {
	if !digits.all(|byte| byte >= '0' and byte <= '9') {
		return Err(NotAReplyLine)
	}
	U16.from_str(Str.from_utf8_lossy(digits)).map_err(|_| NotAReplyLine)
}

read_str = |text| Reply.read(Str.to_utf8(text))

expect read_str("220 Ready\r\n") == Ok({ reply: { code: 220, lines: ["Ready"] }, rest: [] })
expect read_str("211-Features:\r\n211-UTF8\r\n211 End\r\n150 x\r\n") == Ok({ reply: { code: 211, lines: ["Features:", "UTF8", "End"] }, rest: Str.to_utf8("150 x\r\n") })
expect read_str("211-Features:\r\n UTF8\r\n MDTM\r\n211 End\r\n").map_ok(|read| read.reply.lines) == Ok(["Features:", " UTF8", " MDTM", "End"])
expect [read_str("220 Rea"), read_str("211-Features:\r\n UTF8\r\n")] == [Err(Incomplete), Err(Incomplete)]
expect read_str("hello\r\n") == Err(Malformed("hello"))
expect Reply.format({ code: 211, lines: ["Features:", "UTF8", "End"] }) == "211-Features:\r\n211-UTF8\r\n211 End\r\n"
expect [150, 226, 331, 425, 550].map(|code| Reply.kind({ code, lines: [] })) == [Preliminary, Completion, Intermediate, TransientError, PermanentError]
