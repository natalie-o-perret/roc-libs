import Wire
import Dots
import Pop3Command

Pop3 :: [].{
	Command : Pop3Command.Command
	Reply : { ok : Bool, text : Str }
	Err : [Incomplete, InvalidLine, LineTooLong, InvalidReply, TooLarge]
	command : Command -> Try(Str, [InvalidCommand, InvalidLine, LineTooLong])
	command = Pop3Command.encode
	read : List(U8) -> Try({ reply : Reply, rest : List(U8) }, Err)
	read = |buffer| {
		part = Wire.read(buffer, 512)?
		text = Wire.text(part.line)?
		(ok, message) = match text {
			"+OK" => (True, "")
			"-ERR" => (False, "")
			_ if text.starts_with("+OK ") => (True, text.drop_prefix("+OK "))
			_ if text.starts_with("-ERR ") => (False, text.drop_prefix("-ERR "))
			_ => return Err(InvalidReply)
		}
		Ok({ reply: { ok, text: message }, rest: part.rest })
	}

	## Use for RETR, TOP, CAPA and no-argument LIST/UIDL. -ERR has no body.
	read_multi : List(U8), U64 -> Try({ reply : Reply, body : List(U8), rest : List(U8) }, Err)
	read_multi = |buffer, limit| {
		status = read(buffer)?
		if !status.reply.ok {
			return Ok({ reply: status.reply, body: [], rest: status.rest })
		}
		block = Dots.read(status.rest, limit)?
		Ok({ reply: status.reply, body: block.body, rest: block.rest })
	}
}

expect Pop3.read("+OK ready\r\n".to_utf8()) == Ok({ reply: { ok: True, text: "ready" }, rest: [] })
expect Pop3.read("-ERR\r\n".to_utf8()) == Ok({ reply: { ok: False, text: "" }, rest: [] })
expect Pop3.read("+OKbad\r\n".to_utf8()) == Err(InvalidReply)
expect Pop3.read_multi("+OK message\r\n..hello\r\n.\r\n+OK next\r\n".to_utf8(), 100) == Ok({ reply: { ok: True, text: "message" }, body: ".hello\r\n".to_utf8(), rest: "+OK next\r\n".to_utf8() })
expect Pop3.read_multi("-ERR missing\r\n+OK next\r\n".to_utf8(), 0) == Ok({ reply: { ok: False, text: "missing" }, body: [], rest: "+OK next\r\n".to_utf8() })
expect Pop3.read_multi("+OK\r\nx\r\n".to_utf8(), 100) == Err(Incomplete)
