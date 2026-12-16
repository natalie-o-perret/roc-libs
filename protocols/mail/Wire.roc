## Strict CRLF framing shared by SMTP and POP3. Limits include CRLF.
Wire :: [].{
	Err : [Incomplete, InvalidLine, LineTooLong]
	read : List(U8), U64 -> Try({ line : List(U8), rest : List(U8) }, Err)
	read = |buffer, limit| match buffer.find_first_index(|byte| byte == '\n') {
		Ok(end) => {
			if end + 1 > limit {
				return Err(LineTooLong)
			}
			before = buffer.take_first(end)
			if before.last() != Ok('\r') {
				return Err(InvalidLine)
			}
			payload = before.drop_last(1)
			if payload.contains('\r') {
				return Err(InvalidLine)
			}
			Ok({ line: payload, rest: buffer.drop_first(end + 1) })
		}
		Err(_) => {
			if buffer.drop_last(1).contains('\r') {
				return Err(InvalidLine)
			}
			if buffer.len() >= limit {
				return Err(LineTooLong)
			}
			Err(Incomplete)
		}
	}
	text : List(U8) -> Try(Str, [InvalidLine])
	text = |bytes| {
		if !bytes.all(|byte| byte == '\t' or (byte >= 32 and byte <= 126)) {
			return Err(InvalidLine)
		}
		Ok(Str.from_utf8_lossy(bytes))
	}
	line : Str, U64 -> Try(Str, [InvalidLine, LineTooLong])
	line = |raw, limit| {
		_ = Wire.text(raw.to_utf8())?
		if raw.count_utf8_bytes() + 2 > limit {
			return Err(LineTooLong)
		}
		Ok("${raw}\r\n")
	}
}

expect Wire.read("x\r\ny\r\n".to_utf8(), 3) == Ok({ line: ['x'], rest: "y\r\n".to_utf8() })
expect Wire.read("x\r".to_utf8(), 3) == Err(Incomplete)
expect Wire.read("xx\r".to_utf8(), 3) == Err(LineTooLong)
expect Wire.read("x\ny".to_utf8(), 20) == Err(InvalidLine)
expect Wire.read("x\rY".to_utf8(), 20) == Err(InvalidLine)
expect Wire.line("x\r\nQUIT", 512) == Err(InvalidLine)
