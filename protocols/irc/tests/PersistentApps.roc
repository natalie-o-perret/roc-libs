import pf.Tcp
import pf.Cmd
import pf.Duration
import pf.OsStr
import AccountPeer
import AppsPeer
import SocketPeer

PersistentApps :: [].{
	server! : OsStr => Try({}, _)
	server! = |program| {
		child = Cmd.new(program)
			.args(["0"])
			.clear_envs()
			.env("IRC_ACCOUNTS", "alice=alice-test-token\nbob=bob-private-token\nmallory=mallory-private-token")
			.stdout(Pipe)
			.stderr(Inherit)
			.timeout(Duration.seconds(20))
			.spawn!()?
		result = setup!(child)
		closed = child.close!()
		_ = result?
		closed
	}
	run! : U16, Tcp.Connection, Tcp.Connection => Try({}, _)
	run! = |port, alice, bob| {
		_ = AppsPeer.join!(alice)?
		_ = AppsPeer.join!(bob)?
		_ = SocketPeer.expect!(alice, [":bob!roc@localhost JOIN #roc"])?
		_ = AppsPeer.write!(alice, "NICK retained")?
		_ = SocketPeer.expect!(alice, [":alice!roc@localhost NICK retained"])?
		_ = SocketPeer.expect!(bob, [":alice!roc@localhost NICK retained"])?
		_ = AppsPeer.write!(bob, "PRIVMSG #roc seen")?
		_ = SocketPeer.expect!(alice, [seen])?
		_ = AppsPeer.write!(alice, "QUIT")?
		_ = AppsPeer.check(alice.read_line!() == Err(EndOfInput), "QUIT closes transport")?
		_ = AccountPeer.ping!(bob)?
		intruder = AppsPeer.connect!(port)?
		_ = AppsPeer.write!(intruder, "PASS mallory:mallory-private-token\r\nNICK retained\r\nUSER roc 0 * Name")?
		_ = AppsPeer.check(intruder.read_line!() == Err(EndOfInput), "other account cannot take retained nick")?
		_ = AppsPeer.write!(bob, "PRIVMSG #roc missed")?
		_ = dropped!(port)?
		_ = AccountPeer.ping!(bob)?
		_ = AppsPeer.write!(bob, "PRIVMSG #roc after-drop")?
		resumed = AccountPeer.resume!(port, "alice:alice-test-token", "bob", "retained", [seen, missed, after_drop])?
		_ = AppsPeer.write!(resumed, "LOGOUT")?
		_ = AppsPeer.check(resumed.read_line!() == Err(EndOfInput), "LOGOUT closes transport")?
		_ = SocketPeer.expect!(bob, [":retained!roc@localhost QUIT Disconnected"])?
		fresh = AccountPeer.login!(port, "alice:alice-test-token", "fresh", "fresh")?
		_ = AccountPeer.ping!(fresh)?
		_ = AppsPeer.write!(fresh, "LOGOUT bob")?
		_ = SocketPeer.expect!(fresh, [":irc.local 421 fresh LOGOUT :Unknown command"])?
		_ = AccountPeer.ping!(fresh)?
		freed = AccountPeer.login!(port, "mallory:mallory-private-token", "retained", "retained")?
		_ = AccountPeer.ping!(freed)?
		unauthenticated = AppsPeer.connect!(port)?
		_ = AppsPeer.write!(unauthenticated, "LOGOUT")?
		_ = SocketPeer.expect!(unauthenticated, [":irc.local 451 * :Not registered"])?
		_ = AppsPeer.write!(fresh, ":fresh LOGOUT")?
		_ = AppsPeer.check(fresh.read_line!() == Err(EndOfInput), "prefixed logout rejected")?
		_ = AccountPeer.ping!(bob)?
		restored = AccountPeer.login!(port, "alice:alice-test-token", "changed", "fresh")?
		_ = AccountPeer.ping!(restored)?
		_ = AccountPeer.ping!(freed)?
		AccountPeer.ping!(bob)
	}
}

setup! : Cmd.Child => Try({}, _)
setup! = |child| {
	port = AppsPeer.port!(child)?
	alice = AccountPeer.login!(port, "alice:alice-test-token", "alice", "alice")?
	bob = AccountPeer.login!(port, "bob:bob-private-token", "bob", "bob")?
	PersistentApps.run!(port, alice, bob)
}

seen = ":bob!roc@localhost PRIVMSG #roc seen"

missed = ":bob!roc@localhost PRIVMSG #roc missed"

after_drop = ":bob!roc@localhost PRIVMSG #roc after-drop"

## The local socket is released on return, exercising EOF rather than QUIT.
dropped! : U16 => Try({}, _)
dropped! = |port| {
	connection = AccountPeer.resume!(port, "alice:alice-test-token", "different", "retained", [seen, missed])?
	AccountPeer.ping!(connection)
}
