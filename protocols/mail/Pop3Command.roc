import Wire

Pop3Command :: [].{
	Command : [User(Str), Pass(Str), Stat, ListAll, List(U32), UidlAll, Uidl(U32), Retr(U32), Dele(U32), Top(U32, U32), Rset, Noop, Capa, Stls, Quit]
	encode : Command -> Try(Str, [InvalidCommand, InvalidLine, LineTooLong])
	encode = |command| {
		text = match command {
			User(name) => "USER ${argument(name, False)?}"
			Pass(password) => "PASS ${argument(password, True)?}"
			Stat => "STAT"
			ListAll => "LIST"
			List(id) => numbered("LIST", id)?
			UidlAll => "UIDL"
			Uidl(id) => numbered("UIDL", id)?
			Retr(id) => numbered("RETR", id)?
			Dele(id) => numbered("DELE", id)?
			Top(id, count) => "${numbered("TOP", id)?} ${count.to_str()}"
			Rset => "RSET"
			Noop => "NOOP"
			Capa => "CAPA"
			Stls => "STLS"
			Quit => "QUIT"
		}
		Wire.line(text, 255)
	}
}

argument = |text, allow_space| {
	min = if (allow_space) 32 else 33
	if text == "" or !text.to_utf8().all(|byte| byte >= min and byte <= 126) {
		return Err(InvalidCommand)
	}
	Ok(text)
}

numbered = |name, id| {
	if id == 0 {
		return Err(InvalidCommand)
	}
	Ok("${name} ${id.to_str()}")
}

expect Pop3Command.encode(User("alice")) == Ok("USER alice\r\n")
expect Pop3Command.encode(Pass("a secret")) == Ok("PASS a secret\r\n")
expect Pop3Command.encode(Retr(7)) == Ok("RETR 7\r\n")
expect Pop3Command.encode(Top(2, 0)) == Ok("TOP 2 0\r\n")
expect Pop3Command.encode(Dele(0)) == Err(InvalidCommand)
expect Pop3Command.encode(User("two users")) == Err(InvalidCommand)
expect Pop3Command.encode(Pass("x\r\nDELE 1")) == Err(InvalidCommand)
expect Pop3Command.encode(Pass(Str.repeat("x", 506))) == Err(LineTooLong)
