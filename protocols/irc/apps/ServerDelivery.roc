import pf.Monotonic
import pf.Tcp
import irc.Irc
import Net
import ServerAuth

ServerDelivery :: [].{
	Peer : { connection : Tcp.Connection, session : Irc.Server.State, owner : ServerAuth.Identity, accepted : Monotonic, active : Monotonic, ping : Bool }
	State : { sessions : Irc.ServerSessions.State, peers : Dict(U64, Peer) }
	without : Dict(U64, Peer), U64 -> Dict(U64, Peer)
	# Rebuild the small map so removed socket handles are released immediately.
	without = |peers, id| Dict.from_list(peers.to_list().keep_if(|(key, _)| key != id))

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
		[] => match state.sessions.connections.keys().find_first(|id| !state.peers.contains(id)) {
			Ok(id) => {
				out = Irc.ServerSessions.detach(state.sessions, id)?
				flush!({ ..state, sessions: out.state }, out.deliveries)
			}
			Err(_) => Ok(state)
		}
	}

	forward! : State, U64, List(Str) => Try(State, _)
	forward! = |state, id, lines| match lines {
		[] => Ok(state)
		[line, .. as rest] => {
			out = Irc.ServerSessions.receive(state.sessions, id, line)?
			updated = flush!({ ..state, sessions: out.state }, out.deliveries)?
			member = updated.sessions.connections.get(id).map_ok(|key| updated.sessions.room.members.get(key))
			peers = match (updated.peers.get(id), member) {
				(Ok(peer), Ok(Ok(stored))) => updated.peers.insert(id, { ..peer, session: { ..peer.session, nick: stored.nick } })
				_ => updated.peers
			}
			forward!({ ..updated, peers }, id, rest)
		}
	}
}
