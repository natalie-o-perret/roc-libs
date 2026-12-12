import pf.Duration
import pf.Monotonic
import pf.Stdout
import pf.Tcp
import irc.Irc
import BouncerPeer
import Net

BouncerApp :: [].{
	run! : U16, U16, Str, Str => Try({}, _)
	run! = |listen_port, upstream_port, nick, password| {
		_ = (if (upstream_port != 0) Ok({}) else Err(InvalidPort))?
		started = Irc.Bouncer.start({ nick, user: "roc", real_name: "roc-libs bouncer" }, "bouncer.local", 100)?
		upstream = Tcp.connect!("127.0.0.1", upstream_port, { connect_timeout: Duration.seconds(2), io_timeout: Duration.seconds(2) })?.with_line_limit(4608)
		pass = Irc.format({ command: "PASS", params: [password], prefix: NoPrefix, tags: Dict.empty() })
		_ = Net.write!(upstream, started.upstream.prepend(pass))?
		core = register!(started.state, upstream, Monotonic.now!())?
		listener = Tcp.listen!("127.0.0.1", listen_port, Duration.seconds(2))?
		_ = Stdout.line!("LISTEN ${listener.local_port!()?.to_str()}")?
		loop!(listener, upstream, core, password)
	}
}

register! : Irc.Bouncer.State, Tcp.Connection, Monotonic => Try(Irc.Bouncer.State, _)
register! = |state, upstream, since| {
	_ = (if (since.elapsed!().to_millis() >= 10000) Err(RegistrationTimeout) else Ok({}))?
	match Net.read!(upstream)? {
		Ended => Err(UpstreamEnded)
		Idle => register!(state, upstream, since)
		Line(line) => {
			out = Irc.Bouncer.upstream(state, line)?
			_ = Net.write!(upstream, out.upstream)?
			match out.state.upstream.phase {
				Ready => Ok(out.state)
				Closed => Err(UpstreamEnded)
				Registering => register!(out.state, upstream, since)
			}
		}
	}
}

loop! : Tcp.Listener, Tcp.Connection, Irc.Bouncer.State, Str => Try({}, _)
loop! = |listener, upstream, core, password| {
	var $state = { core, peer: Detached }
	while True {
		match Net.read!(upstream)? {
			Ended => {
				return Err(UpstreamEnded)
			}
			Idle => {}
			Line(line) => {
				out = Irc.Bouncer.upstream($state.core, line)?
				$state = BouncerPeer.deliver!($state, upstream, out)?
				if out.state.upstream.phase == Closed {
					return Err(UpstreamEnded)
				}
			}
		}
		$state = BouncerPeer.tick!($state, upstream, password)?
		free = match $state.peer {
			Detached => True
			Connected(_) => False
		}
		match listener.accept!({ accept_timeout: After(Duration.millis(5)), io_timeout: Duration.seconds(2) }) {
			Ok(connection) if free => {
				now = Monotonic.now!()
				attached = Irc.Bouncer.attach($state.core)?
				$state = { core: attached.state, peer: Connected({ connection: connection.with_line_limit(4608), accepted: now, active: now, ping: False }) }
			}
			Ok(connection) => {
				_ = connection.write_utf8!("ERROR :Bouncer already attached\r\n") ?? {}
			}
			Err(TcpErr(TimedOut)) => {}
			Err(err) => {
				return Err(err)
			}
		}
	}
}
