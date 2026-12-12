import pf.Monotonic
import pf.Tcp
import irc.Irc
import Net
import Settings

BouncerPeer :: [].{
	Peer : { connection : Tcp.Connection, accepted : Monotonic, active : Monotonic, ping : Bool }
	State : { core : Irc.Bouncer.State, peer : [Detached, Connected(Peer)] }
	deliver! : State, Tcp.Connection, Irc.Bouncer.Output => Try(State, _)
	deliver! = |state, upstream, out| {
		_ = Net.write!(upstream, out.upstream)?
		match state.peer {
			Detached => Ok({ core: out.state, peer: Detached })
			Connected(peer) => match Net.write!(peer.connection, out.downstream) {
				Ok(_) if !out.close => Ok({ core: out.state, peer: Connected(peer) })
				_ => Ok({ core: Irc.Bouncer.detach(out.state), peer: Detached })
			}
		}
	}
	tick! : State, Tcp.Connection, Str => Try(State, _)
	tick! = |state, upstream, password| match state.peer {
		Detached => Ok(state)
		Connected(peer) => {
			ready = match state.core.downstream {
				Attached(session) => session.phase == Ready
				Detached => False
			}
			if (!ready and peer.accepted.elapsed!().to_millis() >= 10000) or peer.active.elapsed!().to_millis() >= 60000 {
				return Ok({ core: Irc.Bouncer.detach(state.core), peer: Detached })
			}
			match Net.read!(peer.connection).ok_or(Ended) {
				Ended => Ok({ core: Irc.Bouncer.detach(state.core), peer: Detached })
				Idle if ready and !peer.ping and peer.active.elapsed!().to_millis() >= 30000 => {
					match Net.write!(peer.connection, ["PING keepalive"]) {
						Ok(_) => Ok({ ..state, peer: Connected({ ..peer, ping: True }) })
						Err(_) => Ok({ core: Irc.Bouncer.detach(state.core), peer: Detached })
					}
				}
				Idle => Ok(state)
				Line(line) => {
					parsed = Irc.Bouncer.downstream(state.core, line)
					result = match parsed {
						Err(err) => Err(err)
						Ok(out) => match out.auth {
							NoAuth => Ok(out)
							Verify(actual) => Irc.Bouncer.authorise(out.state, Settings.matches(actual, password))
						}
					}
					match result {
						Err(_) => Ok({ core: Irc.Bouncer.detach(state.core), peer: Detached })
						Ok(out) => deliver!({ ..state, peer: Connected({ ..peer, active: Monotonic.now!(), ping: False }) }, upstream, out)
					}
				}
			}
		}
	}
}
