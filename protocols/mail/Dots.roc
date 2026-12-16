import Wire

Dots :: [].{
	Err : [Incomplete, InvalidLine, LineTooLong, TooLarge]

	## Input is canonical CRLF data, including its final CRLF, or empty.
	encode : List(U8), U64 -> Try(List(U8), Err)
	encode = |body, limit| {
		if body.len() > limit {
			return Err(TooLarge)
		}
		var $remaining = body
		var $out = []
		while !$remaining.is_empty() {
			part = Wire.read($remaining, 1000)?
			prefix = if (part.line.first() == Ok('.')) ['.'] else []
			$out = $out.concat(prefix).concat(part.line).concat(['\r', '\n'])
			$remaining = part.rest
		}
		Ok($out.concat(".\r\n".to_utf8()))
	}

	## Read one dot-terminated block. Keep all original bytes after its terminator.
	read : List(U8), U64 -> Try({ body : List(U8), rest : List(U8) }, Err)
	read = |buffer, limit| {
		var $remaining = buffer
		var $out = []
		while !$remaining.is_empty() {
			part = Wire.read($remaining, 1001)?
			if part.line == ['.'] {
				return Ok({ body: $out, rest: part.rest })
			}
			line = if (part.line.first() == Ok('.')) part.line.drop_first(1) else part.line
			if line.len() > 998 {
				return Err(LineTooLong)
			}
			available = limit - $out.len()
			if available < 2 {
				return Err(TooLarge)
			}
			if line.len() > available - 2 {
				return Err(TooLarge)
			}
			$out = $out.concat(line).concat(['\r', '\n'])
			$remaining = part.rest
		}
		Err(Incomplete)
	}
}

expect Dots.encode("a\r\n.\r\n..x\r\n".to_utf8(), 100) == Ok("a\r\n..\r\n...x\r\n.\r\n".to_utf8())
expect Dots.read("a\r\n..\r\n...x\r\n.\r\n250 ok\r\n".to_utf8(), 100) == Ok({ body: "a\r\n.\r\n..x\r\n".to_utf8(), rest: "250 ok\r\n".to_utf8() })
expect Dots.read(".x\r\n.\r\n".to_utf8(), 3) == Ok({ body: "x\r\n".to_utf8(), rest: [] })
expect Dots.read(".\r\n".to_utf8(), 0) == Ok({ body: [], rest: [] })
expect Dots.encode([], 0) == Ok(".\r\n".to_utf8())
expect Dots.read("x\r\n".to_utf8(), 10) == Err(Incomplete)
expect Dots.read("xx\r\n.\r\n".to_utf8(), 3) == Err(TooLarge)
expect Dots.read([0xFF, '\r', '\n', '.', '\r', '\n'], 3) == Ok({ body: [0xFF, '\r', '\n'], rest: [] })
expect Dots.read([0, '\r', '\n', '.', '\r', '\n'], 3) == Ok({ body: [0, '\r', '\n'], rest: [] })
expect Dots.read("x\r\n.\r\n".to_utf8(), 0) == Err(TooLarge)
expect Dots.encode("x\n".to_utf8(), 10) == Err(InvalidLine)
expect Dots.encode("x".to_utf8(), 10) == Err(Incomplete)
expect Dots.encode(Str.repeat("x", 999).concat("\r\n").to_utf8(), 2000) == Err(LineTooLong)
expect {
	bodies = [[], "\r\n".to_utf8(), "a\r\n.b\r\n..\r\n".to_utf8(), [0xFE, '\r', '\n']]
	bodies.all(|body| Dots.encode(body, 100).map_ok(|wire| Dots.read(wire, 100)) == Ok(Ok({ body, rest: [] })))
}
