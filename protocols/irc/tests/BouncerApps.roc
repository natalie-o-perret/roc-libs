import pf.Cmd
import pf.OsStr
import pf.Tcp
import AppsPeer

BouncerApps :: [].{
	run! : OsStr, U16, Tcp.Connection => Try({}, _)
	run! = |program, upstream_port, alice| {
		child = AppsPeer.start!(program, ["0", OsStr.from_str(upstream_port.to_str()), "bnc"])?
		result = check!(child, alice)
		closed = child.close!()
		_ = result?
		closed
	}
}

login! : U16 => Try(Tcp.Connection, _)
login! = |port| {
	connection = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(connection, "PASS local-test-token\r\nNICK frontend\r\nUSER roc 0 * Name")?
	_ = AppsPeer.check(connection.read_line!()? == ":bouncer.local 001 bnc :Welcome to the bouncer", "bouncer accepted nickname")?
	_ = connection.read_line!()?
	Ok(connection)
}

check! : Cmd.Child, Tcp.Connection => Try({}, _)
check! = |child, alice| {
	port = AppsPeer.port!(child)?
	first = login!(port)?
	_ = AppsPeer.join!(first)?
	_ = AppsPeer.check(alice.read_line!()? == ":bnc!roc@localhost JOIN #roc", "bouncer upstream join")?
	_ = AppsPeer.write!(first, "QUIT")?
	_ = AppsPeer.check(first.read_line!() == Err(EndOfInput), "downstream QUIT closes socket")?
	_ = AppsPeer.write!(alice, "PRIVMSG #roc offline")?
	second = login!(port)?
	_ = AppsPeer.check(second.read_line!()? == ":bnc!bouncer@bouncer.local JOIN #roc", "restored join")?
	_ = AppsPeer.check(second.read_line!()? == ":alice!roc@localhost PRIVMSG #roc offline", "offline replay")?
	_ = AppsPeer.check(second.read_line!()?.contains(" 353 bnc "), "fresh NAMES")?
	_ = AppsPeer.check(second.read_line!()?.contains(" 366 bnc "), "end of NAMES")?
	_ = AppsPeer.check(second.read_line!()? == ":irc.local 332 bnc #roc :roc-libs local room", "fresh TOPIC")?
	busy = AppsPeer.connect!(port)?
	_ = AppsPeer.check(busy.read_line!()? == "ERROR :Bouncer already attached", "one downstream bound")?
	_ = AppsPeer.check(busy.read_line!() == Err(EndOfInput), "rejected downstream socket closes")?
	_ = AppsPeer.write!(second, "PRIVMSG #roc :through bouncer")?
	_ = AppsPeer.check(alice.read_line!()? == ":bnc!roc@localhost PRIVMSG #roc :through bouncer", "live relay")?
	_ = AppsPeer.write!(second, "QUIT")?
	_ = AppsPeer.check(second.read_line!() == Err(EndOfInput), "reattached socket closes")?
	_ = AppsPeer.write!(alice, "PING upstream-still-present")?
	_ = AppsPeer.check(alice.read_line!()? == "PONG upstream-still-present", "no upstream QUIT")?
	Ok({})
}
