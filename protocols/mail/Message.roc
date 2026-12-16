import Headers
import Text

Message :: [].{
	Value : { headers : List((Str, Str)), body : List(U8) }
	Err : Headers.Err

	## The input must contain the complete message. Duplicate field order is preserved.
	read : List(U8) -> Try(Value, Err)
	read = Headers.read

	## Raw body bytes are unchanged. Header values must already be ASCII/encoded words.
	write : Value -> Try(List(U8), Err)
	write = |message| Headers.write(message.headers).map_ok(|head| head.concat(message.body))

	## UTF-8 text/plain with Base64 wrapping, safe on a 7-bit SMTP connection.
	text : List((Str, Str)), Str -> Try(List(U8), Err)
	text = |headers, body| {
		reserved = ["mime-version", "content-type", "content-transfer-encoding"]
		if headers.any(|(name, _)| reserved.contains(name.with_ascii_lowercased())) {
			return Err(InvalidHeader)
		}
		mime = [("MIME-Version", "1.0"), ("Content-Type", "text/plain; charset=utf-8"), ("Content-Transfer-Encoding", "base64")]
		write({ headers: headers.concat(mime), body: Text.encode(body) })
	}
	decode_text : Value -> Try(Str, [InvalidHeader, UnsupportedContent, InvalidText])
	decode_text = |message| Text.decode(message.headers, message.body)
}

expect Message.text([("Subject", "hello")], "Bonjour é\r\n").map_ok(|bytes| Message.read(bytes).map_ok(Message.decode_text)) == Ok(Ok(Ok("Bonjour é\r\n")))
expect Message.text([("content-type", "text/html")], "hi") == Err(InvalidHeader)
expect Message.write({ headers: [], body: [0xFF, 0] }) == Ok([13, 10, 0xFF, 0])
expect {
	result = Message.text([], Str.repeat("a", 100)).map_ok(Message.read)
	match result {
		Ok(Ok(message)) => Str.from_utf8_lossy(message.body).split_on("\r\n").all(|line| line.count_utf8_bytes() <= 76)
		_ => False
	}
}
