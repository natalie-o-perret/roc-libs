import pf.Stdout
import pf.Tcp
import irc.Irc
import SocketPeer

BouncerScenario :: [].{
	run! : {} => Try({}, _)
	run! = |_| {
		up = SocketPeer.pair!({})?
		started = Irc.Bouncer.start({ nick: "nick", user: "user", real_name: "Name" }, "bouncer.local", 2)?
		_ = SocketPeer.write!(up.application, started.upstream)?
		_ = SocketPeer.expect!(up.peer, ["NICK nick", "USER user 0 * Name"])?
		_ = SocketPeer.write!(up.peer, [":server 001 nick :Welcome", ":nick!u@h JOIN #Roc", ":other!u@h PRIVMSG #Roc old", ":other!u@h PRIVMSG #Roc missed1", ":other!u@h PRIVMSG #Roc missed2"])?
		cached = read_upstream!(started.state, up.application, 5)?
		_ = SocketPeer.check(cached.history.len() == 2, "bounded offline history")?
		detached = client!(cached, up)?
		_ = SocketPeer.write!(up.peer, ["PING still-alive"])?
		pong = Irc.Bouncer.upstream(detached, up.application.read_line!()?)?
		_ = SocketPeer.write!(up.application, pong.upstream)?
		_ = SocketPeer.expect!(up.peer, ["PONG still-alive"])?
		again = client!(pong.state, up)?
		down = SocketPeer.pair!({})?
		attached = Irc.Bouncer.attach(again)?
		_ = SocketPeer.write!(down.peer, ["PASS incorrect"])?
		pass = Irc.Bouncer.downstream(attached.state, down.application.read_line!()?)?
		denied = Irc.Bouncer.authorise(pass.state, False)?
		_ = SocketPeer.write!(down.application, denied.downstream)?
		_ = SocketPeer.expect!(down.peer, ["ERROR :Access denied"])?
		_ = SocketPeer.check(denied.close and denied.upstream.is_empty(), "refusal does not touch upstream")?
		Stdout.line!("IRC bouncer loopback passed: persistent upstream, authenticated reattachment, bounded replay, fresh NAMES/TOPIC, message relay and local QUIT.")
	}
}

read_upstream! : Irc.Bouncer.State, Tcp.Connection, U64 => Try(Irc.Bouncer.State, _)
read_upstream! = |state, connection, count| if (count == 0) Ok(state) else {
	out = Irc.Bouncer.upstream(state, connection.read_line!()?)?
	read_upstream!(out.state, connection, count - 1)
}

client! : Irc.Bouncer.State, { peer : Tcp.Connection, application : Tcp.Connection } => Try(Irc.Bouncer.State, _)
client! = |state, up| {
	down = SocketPeer.pair!({})?
	attached = Irc.Bouncer.attach(state)?
	_ = SocketPeer.write!(down.peer, ["PASS fixture", "NICK local", "USER user 0 * Name"])?
	pass = Irc.Bouncer.downstream(attached.state, down.application.read_line!()?)?
	_ = SocketPeer.check(pass.auth == Verify("fixture") and pass.downstream.is_empty(), "no replay before verification")?
	auth = Irc.Bouncer.authorise(pass.state, True)?
	named = Irc.Bouncer.downstream(auth.state, down.application.read_line!()?)?
	ready = Irc.Bouncer.downstream(named.state, down.application.read_line!()?)?
	_ = SocketPeer.write!(down.application, ready.downstream)?
	_ = SocketPeer.expect!(down.peer, [":bouncer.local 001 nick :Welcome to the bouncer", ":bouncer.local 376 nick :End of /MOTD command", ":nick!bouncer@bouncer.local JOIN #Roc", ":other!u@h PRIVMSG #Roc missed1", ":other!u@h PRIVMSG #Roc missed2"])?
	_ = SocketPeer.write!(up.application, ready.upstream)?
	_ = SocketPeer.expect!(up.peer, ["NAMES #Roc", "TOPIC #Roc"])?
	_ = SocketPeer.write!(up.peer, [":server 353 nick = #Roc :@nick other"])?
	names = Irc.Bouncer.upstream(ready.state, up.application.read_line!()?)?
	_ = SocketPeer.write!(down.application, names.downstream)?
	_ = SocketPeer.expect!(down.peer, [":server 353 nick = #Roc :@nick other"])?
	_ = SocketPeer.write!(up.peer, [":server 366 nick #Roc :End of /NAMES list"])?
	end_names = Irc.Bouncer.upstream(names.state, up.application.read_line!()?)?
	_ = SocketPeer.write!(down.application, end_names.downstream)?
	_ = SocketPeer.expect!(down.peer, [":server 366 nick #Roc :End of /NAMES list"])?
	_ = SocketPeer.write!(up.peer, [":server 332 nick #Roc :Current topic"])?
	topic = Irc.Bouncer.upstream(end_names.state, up.application.read_line!()?)?
	_ = SocketPeer.write!(down.application, topic.downstream)?
	_ = SocketPeer.expect!(down.peer, [":server 332 nick #Roc :Current topic"])?
	_ = SocketPeer.write!(down.peer, ["PRIVMSG #Roc outgoing"])?
	relayed = Irc.Bouncer.downstream(topic.state, down.application.read_line!()?)?
	_ = SocketPeer.write!(up.application, relayed.upstream)?
	_ = SocketPeer.expect!(up.peer, ["PRIVMSG #Roc outgoing"])?
	_ = SocketPeer.write!(down.peer, ["QUIT :bye"])?
	quit = Irc.Bouncer.downstream(relayed.state, down.application.read_line!()?)?
	_ = SocketPeer.check(quit.close and quit.upstream.is_empty() and quit.state.upstream.phase == Ready, "QUIT detaches only")?
	Ok(quit.state)
}
