import Wire

SmtpCommand :: [].{
	Command : [Ehlo(Str), Helo(Str), MailFrom(Str), RcptTo(Str), Data, Rset, Noop, StartTls, Quit]
	encode : Command -> Try(Str, [InvalidCommand, InvalidLine, LineTooLong])
	encode = |command| {
		text = match command {
			Ehlo(name) => "EHLO ${domain(name)?}"
			Helo(name) => "HELO ${domain(name)?}"
			MailFrom("") => "MAIL FROM:<>"
			MailFrom(address) => "MAIL FROM:<${mailbox(address)?}>"
			RcptTo(address) => "RCPT TO:<${mailbox(address)?}>"
			Data => "DATA"
			Rset => "RSET"
			Noop => "NOOP"
			StartTls => "STARTTLS"
			Quit => "QUIT"
		}
		Wire.line(text, 512)
	}
}

domain = |name| {
	valid = name.split_on(".").all(
		|label| {
			if label == "" or label.count_utf8_bytes() > 63 or label.starts_with("-") or label.ends_with("-") {
				return False
			}
			label.to_utf8().all(|byte| (byte >= 'a' and byte <= 'z') or (byte >= 'A' and byte <= 'Z') or (byte >= '0' and byte <= '9') or byte == '-')
		},
	)
	if name.count_utf8_bytes() > 255 or !valid {
		return Err(InvalidCommand)
	}
	Ok(name)
}

mailbox = |address| {
	# shortcut: unquoted ASCII mailboxes only, extend with quoted paths and SMTPUTF8 when negotiated support exists.
	if address.count_utf8_bytes() > 254 {
		return Err(InvalidCommand)
	}
	parts = address.split_on("@")
	(local, host) = match parts {
		[left, right] if left != "" => (left, right)
		_ => return Err(InvalidCommand)
	}
	if local.count_utf8_bytes() > 64 or local.starts_with(".") or local.ends_with(".") or local.contains("..") {
		return Err(InvalidCommand)
	}
	valid = local.to_utf8().all(|byte| (byte >= 'a' and byte <= 'z') or (byte >= 'A' and byte <= 'Z') or (byte >= '0' and byte <= '9') or "!#$%&'*+-/=?^_`{|}~.".to_utf8().contains(byte))
	if !valid {
		return Err(InvalidCommand)
	}
	_ = domain(host)?
	Ok(address)
}

expect SmtpCommand.encode(Ehlo("example.com")) == Ok("EHLO example.com\r\n")
expect SmtpCommand.encode(MailFrom("")) == Ok("MAIL FROM:<>\r\n")
expect SmtpCommand.encode(RcptTo("user+tag@example.com")) == Ok("RCPT TO:<user+tag@example.com>\r\n")
expect SmtpCommand.encode(RcptTo("")) == Err(InvalidCommand)
expect SmtpCommand.encode(MailFrom("a@example.com>\r\nDATA")) == Err(InvalidCommand)
expect SmtpCommand.encode(Ehlo("x\r\nQUIT")) == Err(InvalidCommand)
expect SmtpCommand.encode(MailFrom("a..b@example.com")) == Err(InvalidCommand)
expect SmtpCommand.encode(MailFrom("é@example.com")) == Err(InvalidCommand)
expect SmtpCommand.encode(RcptTo("a@bad..example")) == Err(InvalidCommand)
