import pf.Tcp
import AppsPeer
import SocketPeer

AccountPeer :: [].{
	login! : U16, Str, Str, Str => Try(Tcp.Connection, _)
	login! = |port, credential, requested, accepted| {
		connection = AppsPeer.connect!(port)?
		_ = AppsPeer.write!(connection, "PASS ${credential}\r\nNICK ${requested}\r\nUSER roc 0 * Name")?
		_ = SocketPeer.expect!(connection, [":irc.local 001 ${accepted} :Welcome to the session", ":irc.local 376 ${accepted} :End of /MOTD command"])?
		Ok(connection)
	}
	resume! : U16, Str, Str, Str, List(Str) => Try(Tcp.Connection, _)
	resume! = |port, credential, requested, nick, messages| {
		connection = login!(port, credential, requested, nick)?
		_ = SocketPeer.expect!(connection, [":${nick}!roc@localhost JOIN #roc"])?
		_ = AppsPeer.check(connection.read_line!()?.contains(" 353 ${nick} = #roc "), "authoritative NAMES")?
		_ = SocketPeer.expect!(connection, [":irc.local 366 ${nick} #roc :End of /NAMES list", ":irc.local 332 ${nick} #roc :roc-libs local room"])?
		_ = SocketPeer.expect!(connection, messages)?
		Ok(connection)
	}
	ping! : Tcp.Connection => Try({}, _)
	ping! = |connection| {
		_ = AppsPeer.write!(connection, "PING barrier")?
		actual = connection.read_line!()?
		AppsPeer.check(actual == "PONG barrier", "keepalive reply: ${Str.inspect(actual)}")
	}
}
