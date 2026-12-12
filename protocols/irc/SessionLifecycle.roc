import Room
import SessionState

SessionLifecycle :: [].{
	attach : SessionState.State, U64, SessionState.Owner, Str -> Try({ state : SessionState.State, nick : Str, replay : List(Str) }, SessionState.Err)
	attach = |state, connection, owner, requested| {
		_ = (if (!state.connections.contains(connection)) Ok({}) else Err(AlreadyAttached))?
		match owner {
			Account(name) => {
				_ = (if (name != "" and name.count_utf8_bytes() <= 128) Ok({}) else Err(InvalidAccount))?
				match state.accounts.get(name) {
					Ok(member) => {
						_ = (if (!state.connections.to_list().any(|(_, id)| id == member)) Ok({}) else Err(AlreadyAttached))?
						stored = state.room.members.get(member) ? |_| UnknownMember
						Ok({ state: { ..state, connections: state.connections.insert(connection, member) }, nick: stored.nick, replay: SessionState.replay(state, member)? })
					}
					Err(_) => create(state, connection, owner, requested)
				}
			}
			Transient => create(state, connection, owner, requested)
		}
	}

	detach : SessionState.State, U64 -> Try(SessionState.Output, SessionState.Err)
	detach = |state, connection| match state.connections.get(connection) {
		Err(_) => Ok({ state, deliveries: [] })
		Ok(member) if state.accounts.to_list().any(|(_, id)| id == member) => Ok({ state: { ..state, connections: state.connections.remove(connection) }, deliveries: [] })
		Ok(_) => logout(state, connection)
	}
	logout : SessionState.State, U64 -> Try(SessionState.Output, SessionState.Err)
	logout = |state, connection| {
		member = state.connections.get(connection) ? |_| NoConnection
		out = Room.remove(state.room, member)?
		updated = { ..state, accounts: Dict.from_list(state.accounts.to_list().keep_if(|(_, id)| id != member)), connections: state.connections.remove(connection), history: state.history.remove(member) }
		Ok(SessionState.emit(updated, out))
	}
}

create : SessionState.State, U64, SessionState.Owner, Str -> Try({ state : SessionState.State, nick : Str, replay : List(Str) }, SessionState.Err)
create = |state, connection, owner, nick| {
	_ = (if (state.next_id < U64.highest) Ok({}) else Err(SessionLimit))?
	room = Room.add(state.room, state.next_id, nick)?
	accounts = match owner {
		Account(name) => state.accounts.insert(name, state.next_id)
		Transient => state.accounts
	}
	Ok({ state: { ..state, room, accounts, connections: state.connections.insert(connection, state.next_id), next_id: state.next_id + 1 }, nick, replay: [] })
}
