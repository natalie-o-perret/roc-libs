## Strict session boundary. The older permissive line parser stays unchanged.
import Line
import Limits

Wire :: [].{
	Err : [InvalidLine, LineTooLong]
	read : Str -> Try(Line.Message, Err)
	read = |raw| {
		text = if (raw.ends_with("\r\n")) raw.drop_suffix("\r\n") else raw.drop_suffix("\n")
		if !safe(text) {
			return Err(InvalidLine)
		}
		if Limits.input_too_long(raw) {
			return Err(LineTooLong)
		}
		msg = Line.parse(text) ? |_| InvalidLine
		bytes = Str.to_utf8(msg.command)
		letters = bytes.all(|byte| byte >= 'A' and byte <= 'Z')
		numeric = bytes.len() == 3 and bytes.all(|byte| byte >= '0' and byte <= '9')
		if msg.command == "" or !(letters or numeric) or msg.params.len() > 15 {
			return Err(InvalidLine)
		}
		Ok(msg)
	}

	line : Str, List(Str) -> Try(Str, Err)
	line = |command, params| {
		msg = { tags: Dict.empty(), prefix: NoPrefix, command, params }
		text = Line.format(msg)
		parsed = read(text)?
		if parsed != msg {
			return Err(InvalidLine)
		}
		Ok(text)
	}

	safe : Str -> Bool
	safe = |text| !Str.to_utf8(text).any(|byte| byte == 0 or byte == '\r' or byte == '\n')
}

expect Wire.read("PING x\r\n").is_ok()
expect Wire.read("PING x\r\n\r\n") == Err(InvalidLine)
expect Wire.read("PING x\r") == Err(InvalidLine)
expect Wire.read("PING x\r\nOPER root").is_err()
expect Wire.read("PING \u(0000)") == Err(InvalidLine)
expect Wire.read("PR1VMSG #c :x") == Err(InvalidLine)
expect Wire.read("PING ".concat(Str.repeat("a", 506))) == Err(LineTooLong)
expect Wire.read("CMD ".concat(Str.join_with(List.repeat("x", 16), " "))) == Err(InvalidLine)
expect Wire.line("PRIVMSG", ["#c", "hello world"]) == Ok("PRIVMSG #c :hello world")
expect Wire.line("PRIVMSG", ["#c\r\nQUIT", "x"]) == Err(InvalidLine)
expect Wire.line("PRIVMSG", ["#c other", "x"]) == Err(InvalidLine)
expect Wire.line("PRIVMSG", ["", "x"]) == Err(InvalidLine)
expect Wire.line("privmsg", ["#c", "x"]) == Err(InvalidLine)
expect Wire.read("${Str.repeat("x", 600)}\r") == Err(InvalidLine)
