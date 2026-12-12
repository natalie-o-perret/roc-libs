import pf.Monotonic
import pf.Tcp
import irc.Irc
import Net
import ServerAuth

ServerPeers :: [].{
	Peer : { connection : Tcp.Connection, session : Irc.Server.State, owner : ServerAuth.Identity, accepted : Monotonic, active : Monotonic, ping : Bool }
	State : { room : Irc.Room.State, peers : Dict(U64, Peer) }
	tick! : State, List(U64), ServerAuth.Config => Try(State, _)
	tick! = |state, ids, auth| match ids {
		[] => Ok(state)
		[id, .. as rest] => {
			updated = match state.peers.get(id) {
				Err(_) => state
				Ok(peer) => step!(state, id, peer, auth).ok_or({ ..state, peers: without(state.peers, id) })
			}
			cleaned = flush!(updated, [])?
			tick!(cleaned, rest, auth)
		}
	}
	flush! : State, List({ id : U64, line : Str }) => Try(State, _)
	flush! = |state, deliveries| match deliveries {
		[item, .. as rest] => {
			peers = match state.peers.get(item.id) {
				Ok(peer) => match Net.write!(peer.connection, [item.line]) {
					Ok(_) => state.peers
					Err(_) => without(state.peers, item.id)
				}
				Err(_) => state.peers
			}
			flush!({ ..state, peers }, rest)
		}
		[] => match state.room.members.keys().find_first(|id| !state.peers.contains(id)) {
			Ok(id) => {
				out = Irc.Room.remove(state.room, id)?
				flush!({ ..state, room: out.state }, out.deliveries)
			}
			Err(_) => Ok(state)
		}
	}
	without : Dict(U64, Peer), U64 -> Dict(U64, Peer)
	# Rebuild the small map so removed socket handles are released immediately.
	without = |peers, id| Dict.from_list(peers.to_list().keep_if(|(key, _)| key != id))
}

step! : ServerPeers.State, U64, ServerPeers.Peer, ServerAuth.Config => Try(ServerPeers.State, _)
step! = |state, id, peer, auth| {
	_ = (if (peer.session.phase != Ready and peer.accepted.elapsed!().to_millis() >= 10000) Err(RegistrationTimeout) else Ok({}))?
	_ = (if (peer.active.elapsed!().to_millis() >= 60000) Err(IdleTimeout) else Ok({}))?
	match Net.read!(peer.connection)? {
		Ended => Ok({ ..state, peers: ServerPeers.without(state.peers, id) })
		Idle => {
			if peer.session.phase == Ready and !peer.ping and peer.active.elapsed!().to_millis() >= 30000 {
				_ = Net.write!(peer.connection, ["PING keepalive"])?
				Ok({ ..state, peers: state.peers.insert(id, { ..peer, ping: True }) })
			} else Ok(state)
		}
		Line(line) => {
			input = Irc.Server.receive(peer.session, line)?
			(out, owner) = match input.auth {
				NoAuth => (input, peer.owner)
				Verify(actual) => {
					occupied = state.peers.to_list().keep_if(|(other, _)| other != id).map(|(_, connected)| connected.owner)
					verified = ServerAuth.verify(auth, actual, occupied)
					(Irc.Server.authorise(input.state, verified.is_ok())?, verified.ok_or(Transient))
				}
			}
			room = if (out.state.phase == Ready and peer.session.phase != Ready) Irc.Room.add(state.room, id, out.state.nick)? else state.room
			_ = Net.write!(peer.connection, out.send)?
			peers = if (out.state.phase == Closed) ServerPeers.without(state.peers, id) else state.peers.insert(id, { ..peer, session: out.state, owner, active: Monotonic.now!(), ping: False })
			forward!({ room, peers }, id, out.forward)
		}
	}
}

forward! : ServerPeers.State, U64, List(Str) => Try(ServerPeers.State, _)
forward! = |state, id, lines| match lines {
	[] => Ok(state)
	[line, .. as rest] => {
		out = Irc.Room.receive(state.room, id, line)?
		updated = ServerPeers.flush!({ ..state, room: out.state }, out.deliveries)?
		peers = match (updated.peers.get(id), out.state.members.get(id)) {
			(Ok(peer), Ok(member)) => updated.peers.insert(id, { ..peer, session: { ..peer.session, nick: member.nick } })
			_ => updated.peers
		}
		forward!({ ..updated, peers }, id, rest)
	}
}
