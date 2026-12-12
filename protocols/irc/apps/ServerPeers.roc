import pf.Monotonic
import irc.Irc
import Net
import ServerAuth
import ServerDelivery

ServerPeers :: [].{
	Peer : ServerDelivery.Peer
	State : ServerDelivery.State
	tick! : State, List(U64), ServerAuth.Config => Try(State, _)
	tick! = |state, ids, auth| match ids {
		[] => Ok(state)
		[id, .. as rest] => {
			updated = match state.peers.get(id) {
				Err(_) => state
				Ok(peer) => step!(state, id, peer, auth).ok_or({ ..state, peers: ServerDelivery.without(state.peers, id) })
			}
			cleaned = ServerDelivery.flush!(updated, [])?
			tick!(cleaned, rest, auth)
		}
	}
}

step! : ServerPeers.State, U64, ServerPeers.Peer, ServerAuth.Config => Try(ServerPeers.State, _)
step! = |state, id, peer, auth| {
	if peer.session.phase != Ready and peer.accepted.elapsed!().to_millis() >= 10000 {
		return Err(RegistrationTimeout)
	}
	if peer.active.elapsed!().to_millis() >= 60000 {
		return Err(IdleTimeout)
	}
	match Net.read!(peer.connection)? {
		Ended => Ok({ ..state, peers: ServerDelivery.without(state.peers, id) })
		Idle => {
			if peer.session.phase == Ready and !peer.ping and peer.active.elapsed!().to_millis() >= 30000 {
				_ = Net.write!(peer.connection, ["PING keepalive"])?
				Ok({ ..state, peers: state.peers.insert(id, { ..peer, ping: True }) })
			} else Ok(state)
		}
		Line(line) => {
			input = Irc.Server.receive(peer.session, line)?
			msg = Irc.parse(line)?
			if peer.session.phase == Ready and msg.command == "LOGOUT" and msg.params.is_empty() {
				out = Irc.ServerSessions.logout(state.sessions, id)?
				return ServerDelivery.flush!({ sessions: out.state, peers: ServerDelivery.without(state.peers, id) }, out.deliveries)
			}
			(out, owner) = match input.auth {
				NoAuth => (input, peer.owner)
				Verify(actual) => {
					occupied = state.peers.to_list()
						.keep_if(|(other, _)| other != id)
						.map(|(_, connected)| connected.owner)
					verified = ServerAuth.verify(auth, actual, occupied)
					(Irc.Server.authorise(input.state, verified.is_ok())?, verified.ok_or(Transient))
				}
			}
			(sessions, session, send) = if out.state.phase == Ready and peer.session.phase != Ready {
				attached = Irc.ServerSessions.attach(state.sessions, id, owner, out.state.nick)?
				accepted = { ..out.state, nick: attached.nick }
				welcome = Irc.Server.reply(accepted, "001", ["Welcome to the session"])?
				motd = Irc.Server.reply(accepted, "376", ["End of /MOTD command"])?
				lines = [welcome, motd].concat(attached.replay)
				(attached.state, accepted, lines)
			} else (state.sessions, out.state, out.send)
			_ = Net.write!(peer.connection, send)?
			peers = match session.phase {
				Closed => ServerDelivery.without(state.peers, id)
				_ => state.peers.insert(id, { ..peer, session, owner, active: Monotonic.now!(), ping: False })
			}
			ServerDelivery.forward!({ sessions, peers }, id, out.forward)
		}
	}
}
