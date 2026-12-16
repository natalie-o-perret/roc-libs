import SmtpCommand
import SmtpReply
import Dots

Smtp :: [].{
	Command : SmtpCommand.Command
	Reply : SmtpReply.Reply
	command : Command -> Try(Str, [InvalidCommand, InvalidLine, LineTooLong])
	command = SmtpCommand.encode

	## Strict same-code multiline replies, at most 128 lines of 512 bytes.
	read : List(U8) -> Try({ reply : Reply, rest : List(U8) }, SmtpReply.Err)
	read = SmtpReply.read

	## Send only after DATA receives 354. Check the final 250 before reporting success.
	data : List(U8), U64 -> Try(List(U8), Dots.Err)
	data = |body, limit| {
		if body.any(|byte| byte == 0 or byte > 127) {
			return Err(InvalidLine)
		}
		Dots.encode(body, limit)
	}
	read_data : List(U8), U64 -> Try({ body : List(U8), rest : List(U8) }, Dots.Err)
	read_data = |buffer, limit| {
		block = Dots.read(buffer, limit)?
		if block.body.any(|byte| byte == 0 or byte > 127) {
			return Err(InvalidLine)
		}
		Ok(block)
	}
	classify : Reply -> [Success, Continue, TemporaryFailure, PermanentFailure, Unknown]
	classify = |reply| match reply.code // 100 {
		2 => Success
		3 => Continue
		4 => TemporaryFailure
		5 => PermanentFailure
		_ => Unknown
	}
}

expect Smtp.command(StartTls) == Ok("STARTTLS\r\n")
expect Smtp.classify({ code: 450, lines: [] }) == TemporaryFailure
expect Smtp.data([0, '\r', '\n'], 100) == Err(InvalidLine)
expect Smtp.data([0xFF, '\r', '\n'], 100) == Err(InvalidLine)
