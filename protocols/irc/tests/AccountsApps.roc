import pf.Cmd
import pf.Duration
import pf.OsStr
import pf.Tcp
import AppsPeer
import PersistentApps

AccountsApps :: [].{
	run! : OsStr, OsStr => Try({}, _)
	run! = |server, client| {
		child = Cmd.new(server)
			.args(["0"])
			.clear_envs()
			.env("IRC_ACCOUNTS", "alice=alice-test-token\nbob=bob-private-token\ncli=client-test-token\nmallory=mallory-private-token")
			.stdout(Pipe)
			.stderr(Inherit)
			.timeout(Duration.seconds(20))
			.spawn!()?
		result = check!(child, client)
		closed = child.close!()
		_ = result?
		closed
	}
}

check! : Cmd.Child, OsStr => Try({}, _)
check! = |child, client| {
	port = AppsPeer.port!(child)?
	alice = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(alice, "PASS alice:alice-test-token\r\nNICK alice\r\nUSER roc 0 * Name")?
	_ = AppsPeer.check(alice.read_line!()? == ":irc.local 001 alice :Welcome to the session", "account welcome")?
	_ = alice.read_line!()?
	_ = reject!(port, "bob:alice-test-token")?
	_ = reject!(port, "unknown:alice-test-token")?
	_ = reject!(port, "local-test-token")?
	_ = reject!(port, "alice:alice-test-token")?
	bob = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(bob, "PASS bob:bob-private-token\r\nNICK bob\r\nUSER roc 0 * Name")?
	_ = AppsPeer.check(bob.read_line!()? == ":irc.local 001 bob :Welcome to the session", "independent account")?
	_ = bob.read_line!()?
	output = Cmd.new(client)
		.args([OsStr.from_str(port.to_str()), "cli", "LOGOUT", "JOIN #roc"])
		.clear_envs()
		.env("IRC_PASSWORD", "cli:client-test-token")
		.timeout(Duration.seconds(5))
		.capture!()?
	_ = AppsPeer.check(output.contains("001 cli"), "account credentials from CLI client")?
	_ = AppsPeer.write!(alice, "PING ownership")?
	_ = AppsPeer.check(alice.read_line!()? == "PONG ownership", "owner connection stays attached")?
	_ = AppsPeer.write!(bob, "PING independent")?
	_ = AppsPeer.check(bob.read_line!()? == "PONG independent", "other account stays attached")?
	PersistentApps.run!(port, alice, bob)
}

reject! : U16, Str => Try({}, _)
reject! = |port, credential| {
	connection = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(connection, "PASS ${credential}")?
	_ = AppsPeer.check(connection.read_line!().map_err(|err| Refusal(Str.inspect(err)))? == "ERROR :Access denied", "generic account refusal")?
	AppsPeer.check(connection.read_line!() == Err(EndOfInput), "refused account socket closes")
}
