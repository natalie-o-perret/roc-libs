import pf.Duration
import pf.Monotonic
import pf.Stdout
import pf.Tcp
import irc.Irc
import Net

ClientApp :: [].{
	run! : U16, Str, List(Str), Str => Try({}, _)
	run! = |port, nick, commands, password| {
		_ = (if (port != 0) Ok({}) else Err(InvalidPort))?
		started = Irc.Client.start({ nick, user: "roc", real_name: "roc-libs client" })?
		connection = Tcp.connect!("127.0.0.1", port, { connect_timeout: Duration.seconds(2), io_timeout: Duration.seconds(2) })?.with_line_limit(4608)
		pass = Irc.format({ command: "PASS", params: [password], prefix: NoPrefix, tags: Dict.empty() })
		_ = Net.write!(connection, started.send.prepend(pass))?
		loop!(connection, started.state, commands, Monotonic.now!())
	}
}

loop! : Tcp.Connection, Irc.Client.State, List(Str), Monotonic => Try({}, _)
loop! = |connection, state, commands, since| {
	_ = (if (state.phase != Ready and since.elapsed!().to_millis() >= 10000) Err(RegistrationTimeout) else Ok({}))?
	match Net.read!(connection)? {
		Ended => if (state.phase == Ready) Ok({}) else Err(RegistrationFailed)
		Idle => loop!(connection, state, commands, since)
		Line(line) => {
			out = Irc.Client.receive(state, line)?
			_ = Net.write!(connection, out.send)?
			_ = Stdout.line!(Str.inspect(line))?
			if out.state.phase == Closed {
				return Err(ServerClosed)
			}
			if state.phase != Ready and out.state.phase == Ready {
				_ = send!(connection, out.state, commands)?
				loop!(connection, out.state, [], since)
			} else loop!(connection, out.state, commands, since)
		}
	}
}

send! : Tcp.Connection, Irc.Client.State, List(Str) => Try({}, _)
send! = |connection, state, commands| match commands {
	[] => Ok({})
	[text, .. as rest] => {
		msg = Irc.parse(text) ? |_| InvalidCommand
		_ = (if (msg.prefix == NoPrefix and msg.tags.is_empty()) Ok({}) else Err(InvalidCommand))?
		line = Irc.Client.send(state, msg.command, msg.params)?
		_ = Net.write!(connection, [line])?
		if (["QUIT", "LOGOUT"].contains(msg.command)) Ok({}) else send!(connection, state, rest)
	}
}
