app [main!] {
	irc: "../main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import pf.Duration
import pf.Stdout
import pf.Tcp
import irc.Irc
import BouncerScenario

main! = |_args| {
	listener = Tcp.listen!("127.0.0.1", 0, Duration.seconds(2))?
	port = listener.local_port!()?
	client = Tcp.connect!("127.0.0.1", port, { connect_timeout: Duration.seconds(2), io_timeout: Duration.seconds(2) })?.with_line_limit(4608)
	server = listener.accept!({ accept_timeout: After(Duration.seconds(2)), io_timeout: Duration.seconds(2) })?.with_line_limit(4608)
	_ = listener.close!()?
	initial = Irc.Server.start("bouncer.local")?
	_ = client.write_utf8!("PASS fixture\r\nNICK ni")?
	_ = client.write_utf8!("ck\r\nUSER user 0 * :Real Name\r\n")?
	auth = Irc.Server.receive(initial, server.read_line!()?)?
	_ = check(auth.auth == Verify("fixture") and auth.send.is_empty(), "verification before welcome")?
	verified = Irc.Server.authorise(auth.state, True)?
	named = Irc.Server.receive(verified.state, server.read_line!()?)?
	registered = Irc.Server.receive(named.state, server.read_line!()?)?
	_ = check(registered.state.phase == Ready, "server registration")?
	_ = write!(server, registered.send)?
	started = Irc.Client.start({ nick: "nick", user: "user", real_name: "Real Name" })?
	welcome = Irc.Client.receive(started.state, client.read_line!()?)?
	_ = Irc.Client.receive(welcome.state, client.read_line!()?)?
	_ = check(welcome.state.phase == Ready, "client welcome")?
	_ = server.write_utf8!("PING :two words\r\n")?
	pong = Irc.Client.receive(welcome.state, client.read_line!()?)?
	_ = write!(client, pong.send)?
	_ = check(server.read_line!()? == "PONG :two words", "keepalive bytes")?
	join = Irc.Client.send(welcome.state, "JOIN", ["#roc"])?
	_ = write!(client, [join])?
	joined = Irc.Server.receive(registered.state, server.read_line!()?)?
	_ = check(joined.forward == ["JOIN #roc"], "validated command dispatch")?
	denied = Irc.Server.authorise(auth.state, False)?
	_ = check(denied.state.phase == Closed and denied.forward.is_empty(), "authentication refusal")?
	_ = Stdout.line!("IRC client/server loopback passed: fragmented registration, authentication, welcome, PING/PONG and command dispatch.")?
	BouncerScenario.run!({})
}

write! : Tcp.Connection, List(Str) => Try({}, _)
write! = |connection, lines| match lines {
	[] => Ok({})
	[line, .. as rest] => {
		_ = connection.write_utf8!("${line}\r\n")?
		write!(connection, rest)
	}
}

check : Bool, Str -> Try({}, [Mismatch(Str)])
check = |condition, label| if (condition) Ok({}) else Err(Mismatch(label))

expect check(True, "ok") == Ok({})
expect check(False, "failure") == Err(Mismatch("failure"))
