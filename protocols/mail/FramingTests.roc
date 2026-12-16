import Smtp
import Pop3
import Message

FramingTests :: [].{
	exchange = |body| {
		headers = [("From", "sender@example.com"), ("To", "recipient@example.com"), ("Subject", "test"), ("Date", "Wed, 16 Dec 2026 10:00:00 +0000")]
		message = Message.text(headers, body)?
		transmitted = Smtp.data(message, 1048576)?
		retrieved = Pop3.read_multi("+OK message follows\r\n".to_utf8().concat(transmitted), 1048576)?
		parsed = Message.read(retrieved.body)?
		Message.decode_text(parsed)
	}
}

expect {
	bytes = "250-hello\r\n250 SIZE 1000\r\n".to_utf8()
	bytes.map_with_index(|_, index| Smtp.read(bytes.take_first(index))).all(|result| result == Err(Incomplete))
}
expect {
	bytes = "+OK message\r\nSubject: x\r\n\r\n..x\r\n.\r\n".to_utf8()
	bytes.map_with_index(|_, index| Pop3.read_multi(bytes.take_first(index), 100)).all(|result| result == Err(Incomplete))
}
expect {
	bytes = "Subject: x\r\n\r\n".to_utf8()
	bytes.map_with_index(|_, index| Message.read(bytes.take_first(index))).all(|result| result == Err(Incomplete))
}
expect {
	body = ".".concat(Str.repeat("x", 997)).concat("\r\n").to_utf8()
	Smtp.data(body, 1000).map_ok(|wire| Smtp.read_data(wire, 1000)) == Ok(Ok({ body, rest: [] }))
}
expect Smtp.data("hi\r\n".to_utf8(), 3) == Err(TooLarge)
expect Smtp.read("250 ".concat(Str.repeat("x", 506)).concat("\r\n").to_utf8()).is_ok()
expect Smtp.read("250 ".concat(Str.repeat("x", 507)).concat("\r\n").to_utf8()) == Err(LineTooLong)
expect Smtp.read("250 bad\n".to_utf8()) == Err(InvalidLine)
expect Smtp.command(RcptTo("User@Example.com")) == Ok("RCPT TO:<User@Example.com>\r\n")
expect Smtp.command(RcptTo("User@example.com,other@example.com")) == Err(InvalidCommand)
expect Smtp.command(MailFrom(Str.repeat("a", 65).concat("@example.com"))) == Err(InvalidCommand)
expect Pop3.command(Pass(Str.repeat("x", 248))).map_ok(Str.count_utf8_bytes) == Ok(255)
expect Pop3.command(Pass(Str.repeat("x", 249))) == Err(LineTooLong)
expect Pop3.read("+OK ".concat(Str.repeat("x", 507)).concat("\r\n").to_utf8()) == Err(LineTooLong)
expect Pop3.read_multi([43, 79, 75, 13, 10, 0, 0xFF, 13, 10, 46, 13, 10], 4).map_ok(|result| result.body) == Ok([0, 0xFF, 13, 10])
expect {
	bodies = ["", "hello", ".\r\n..\r\n", "é😀\r\n", Str.repeat("a", 100000)]
	bodies.all(|body| Message.text([], body).map_ok(|bytes| Message.read(bytes).map_ok(Message.decode_text)) == Ok(Ok(Ok(body))))
}
expect Message.read("X: a\n\n".to_utf8()) == Err(InvalidLine)
expect Message.write({ headers: [("X", Str.repeat("a", 996))], body: [] }) == Err(LineTooLong)
expect FramingTests.exchange("Hello é😀\r\n.\r\n") == Ok("Hello é😀\r\n.\r\n")
expect FramingTests.exchange("") == Ok("")
