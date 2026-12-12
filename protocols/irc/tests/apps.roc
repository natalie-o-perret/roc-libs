app [main!] {
	irc: "../main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import pf.Cmd
import pf.Duration
import pf.OsStr
import pf.Stdout
import AppsPeer
import BouncerApps
import AccountsApps
import PersistentApps

main! = |args| match args {
	[marker, .. as rest] if marker == OsStr.from_str("--") => main!(rest)
	[server] => {
		_ = PersistentApps.server!(server)?
		Stdout.line!("Server-owned bouncer passed: retained identity, offline replay, EOF recovery, account isolation and LOGOUT.")
	}
	[server, client, bouncer] => {
		child = AppsPeer.start!(server, ["0"])?
		result = run!(child, client, bouncer)
		closed = child.close!()
		_ = result.map_err(|err| LegacyCheck(Str.inspect(err)))?
		_ = closed?
		_ = AccountsApps.run!(server, client).map_err(|err| AccountsCheck(Str.inspect(err)))?
		Stdout.line!("IRC executables passed: legacy client/server/bouncer, account-owned server reattachment, offline replay, EOF recovery, isolation and LOGOUT.")
	}
	_ => Err(Usage("apps <server-binary> [<client-binary> <bouncer-binary>]"))
}

run! : Cmd.Child, OsStr, OsStr => Try({}, _)
run! = |child, client, bouncer| {
	port = AppsPeer.port!(child)?
	alice = AppsPeer.login!(port, "alice")?
	_ = AppsPeer.join!(alice)?
	bob = AppsPeer.login!(port, "bob")?
	_ = AppsPeer.join!(bob)?
	_ = AppsPeer.check(alice.read_line!()? == ":bob!roc@localhost JOIN #roc", "join broadcast")?
	_ = AppsPeer.write!(bob, "PRIVMSG #roc :hello alice")?
	_ = AppsPeer.check(alice.read_line!()? == ":bob!roc@localhost PRIVMSG #roc :hello alice", "chat bytes")?
	bad = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(bad, "PASS wrong-password")?
	_ = AppsPeer.check(bad.read_line!()? == "ERROR :Access denied", "authentication refusal")?
	_ = AppsPeer.check(bad.read_line!() == Err(EndOfInput), "refused socket closes")?
	collision = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(collision, "PASS local-test-token\r\nNICK ALICE\r\nUSER roc 0 * Name")?
	_ = AppsPeer.check(collision.read_line!() == Err(EndOfInput), "nickname collision disconnect")?
	oversized = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(oversized, Str.repeat("x", 5000))?
	oversized_end = oversized.read_line!()
	_ = AppsPeer.check(oversized_end.is_err() and oversized_end != Err(TcpErr(TimedOut)), "oversized peer disconnected")?
	_ = AppsPeer.write!(alice, "PING healthy")?
	_ = AppsPeer.check(alice.read_line!()? == "PONG healthy", "healthy peer survives malformed peer")?
	_ = AppsPeer.write!(bob, "NICK robert")?
	_ = AppsPeer.check(alice.read_line!()? == ":bob!roc@localhost NICK robert", "nickname broadcast")?
	_ = bob.read_line!()?
	_ = AppsPeer.write!(bob, "QUIT")?
	_ = AppsPeer.check(alice.read_line!()? == ":robert!roc@localhost QUIT Disconnected", "disconnect cleanup")?
	closed = bob.read_line!()
	_ = AppsPeer.check(closed == Err(EndOfInput), "QUIT closes socket: ${Str.inspect(closed)}")?
	output = Cmd.new(client)
		.args([OsStr.from_str(port.to_str()), "cli", "JOIN #roc", "PRIVMSG #roc :from cli", "QUIT"])
		.env("IRC_PASSWORD", "local-test-token")
		.timeout(Duration.seconds(5))
		.capture!()?
	_ = AppsPeer.check(output.contains("001 cli"), "CLI welcome")?
	_ = AppsPeer.check(alice.read_line!()? == ":cli!roc@localhost JOIN #roc", "CLI join")?
	message = alice.read_line!()?
	_ = AppsPeer.check(message == ":cli!roc@localhost PRIVMSG #roc :from cli", "CLI message: ${Str.inspect(message)}")?
	_ = AppsPeer.check(alice.read_line!()? == ":cli!roc@localhost QUIT Disconnected", "CLI quit")?
	timed = AppsPeer.connect!(port)?
	_ = AppsPeer.check(timed.with_timeout(Duration.seconds(12)).read_line!() == Err(EndOfInput), "registration deadline closes socket")?
	_ = BouncerApps.run!(bouncer, port, alice)?
	Ok({})
}
