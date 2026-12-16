import Wire

Headers :: [].{
	Err : [Incomplete, InvalidLine, LineTooLong, InvalidHeader, TooLarge]
	read : List(U8) -> Try({ headers : List((Str, Str)), body : List(U8) }, Err)
	read = |buffer| {
		var $remaining = buffer
		var $fields = []
		var $used = 0
		while !$remaining.is_empty() {
			part = Wire.read($remaining, 1000)?
			$used = $used + part.line.len() + 2
			if $used > 65536 {
				return Err(TooLarge)
			}
			if part.line.is_empty() {
				return Ok({ headers: $fields, body: part.rest })
			}
			text = Wire.text(part.line)?
			if text.starts_with(" ") or text.starts_with("\t") {
				(key, value) = $fields.last().map_err(|_| InvalidHeader)?
				$fields = $fields.drop_last(1).append((key, value.concat(text)))
			} else {
				parts = text.split_first(":").map_err(|_| InvalidHeader)?
				key = name(parts.before)?
				$fields = $fields.append((key, parts.after.drop_prefix(" ")))
			}
			$remaining = part.rest
		}
		Err(Incomplete)
	}
	write : List((Str, Str)) -> Try(List(U8), Err)
	write = |headers| {
		bytes = headers.fold_try(
			[],
			|out, (key, value)| {
				_ = name(key)?
				encoded = Wire.line("${key}: ${value}", 1000)?.to_utf8()
				if out.len() + encoded.len() + 2 > 65536 {
					return Err(TooLarge)
				}
				Ok(out.concat(encoded))
			},
		)?
		Ok(bytes.concat(['\r', '\n']))
	}
}

name = |key| {
	if key == "" or !key.to_utf8().all(|byte| byte >= 33 and byte <= 126 and byte != ':') {
		return Err(InvalidHeader)
	}
	Ok(key)
}

expect Headers.read("Subject: hello\r\n world\r\nX-Test: one\r\nX-Test: two\r\n\r\nbody".to_utf8()) == Ok({ headers: [("Subject", "hello world"), ("X-Test", "one"), ("X-Test", "two")], body: "body".to_utf8() })
expect Headers.read([13, 10, 0, 0xFF]) == Ok({ headers: [], body: [0, 0xFF] })
expect Headers.read(" continuation\r\n\r\n".to_utf8()) == Err(InvalidHeader)
expect Headers.read("X: a\r\n".to_utf8()) == Err(Incomplete)
expect Headers.write([("Subject", "hi\r\nBcc: other@example.com")]) == Err(InvalidLine)
expect Headers.write([("Bad Key", "value")]) == Err(InvalidHeader)
expect Headers.write([("Subject", "é")]) == Err(InvalidLine)
expect Headers.read(Str.repeat("X: value\r\n", 7000).concat("\r\n").to_utf8()) == Err(TooLarge)
