import pf.Cmd
import pf.Duration
import pf.OsStr
import pf.Tcp

AppsPeer :: [].{
	start! : OsStr, List(OsStr) => Try(Cmd.Child, _)
	start! = |program, args| Cmd.new(program)
		.args(args)
		.clear_envs()
		.env("IRC_PASSWORD", "local-test-token")
		.stdout(Pipe)
		.stderr(Inherit)
		.timeout(Duration.seconds(30))
		.output_limit(MaxBytes(16384))
		.spawn!()
	port! : Cmd.Child => Try(U16, _)
	port! = |child| port_bytes!(child, [])
	connect! : U16 => Try(Tcp.Connection, _)
	connect! = |port| Ok(Tcp.connect!("127.0.0.1", port, { connect_timeout: Duration.seconds(2), io_timeout: Duration.seconds(2) })?.with_line_limit(4608))
	write! : Tcp.Connection, Str => Try({}, _)
	write! = |connection, text| connection.write_utf8!("${text}\r\n")
	login! : U16, Str => Try(Tcp.Connection, _)
	login! = |port, nick| {
		connection = connect!(port)?
		_ = write!(connection, "PASS local-test-token\r\nNICK ${nick}\r\nUSER roc 0 * :Local user")?
		_ = check(connection.read_line!()? == ":irc.local 001 ${nick} :Welcome to the session", "welcome")?
		_ = connection.read_line!()?
		Ok(connection)
	}
	join! : Tcp.Connection => Try({}, _)
	join! = |connection| {
		_ = write!(connection, "JOIN #roc")?
		_ = connection.read_line!()?
		_ = connection.read_line!()?
		_ = connection.read_line!()?
		Ok({})
	}
	check : Bool, Str -> Try({}, [Mismatch(Str)])
	check = |condition, label| if (condition) Ok({}) else Err(Mismatch(label))
}

port_bytes! : Cmd.Child, List(U8) => Try(U16, _)
port_bytes! = |child, bytes| {
	_ = AppsPeer.check(bytes.len() < 128, "bounded startup line")?
	text = Str.from_utf8_lossy(bytes)
	if text.ends_with("\n") {
		return U16.from_str(text.drop_prefix("LISTEN ").drop_suffix("\n")).map_err(|_| BadStartup)
	}
	chunk = match child.read!(Duration.seconds(3))? {
		Stdout(value) => value
		Stderr(_) => {
			return Err(BadStartup)
		}
	}
	port_bytes!(child, bytes.concat(chunk))
}
