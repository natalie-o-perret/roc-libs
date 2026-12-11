## Strict session boundary. The older permissive line parser stays unchanged.
import Line
import Limits

Wire :: [].{
	Err : [InvalidLine, LineTooLong]
	read : Str -> Try(Line.Message, Err)
	read = |raw| {
		text = if (raw.ends_with("\r\n")) raw.drop_suffix("\r\n") else raw.drop_suffix("\n")
		_ = (if (safe(text)) Ok({}) else Err(InvalidLine))?
		_ = (if (Limits.input_too_long(raw)) Err(LineTooLong) else Ok({}))?
		msg = Line.parse(text) ? |_| InvalidLine
		bytes = Str.to_utf8(msg.command)
		letters = bytes.all(|byte| byte >= 'A' and byte <= 'Z')
		numeric = bytes.len() == 3 and bytes.all(|byte| byte >= '0' and byte <= '9')
		if (msg.command != "" and (letters or numeric) and msg.params.len() <= 15) Ok(msg) else Err(InvalidLine)
	}

	line : Str, List(Str) -> Try(Str, Err)
	line = |command, params| {
		msg = { tags: Dict.empty(), prefix: NoPrefix, command, params }
		text = Line.format(msg)
		parsed = read(text)?
		if (parsed == msg) Ok(text) else Err(InvalidLine)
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
