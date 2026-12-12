import Room
import SessionState

SessionLifecycle :: [].{
	Attachment : { state : SessionState.State, nick : Str, replay : List(Str) }
	attach : SessionState.State, U64, SessionState.Owner, Str -> Try(Attachment, SessionState.Err)
	attach = |state, connection, owner, requested| {
		if state.connections.contains(connection) {
			return Err(AlreadyAttached)
		}
		match owner {
			Account(name) => account(state, connection, name, requested)
			Transient => create(state, connection, owner, requested)
		}
	}

	detach : SessionState.State, U64 -> Try(SessionState.Output, SessionState.Err)
	detach = |state, connection| match state.connections.get(connection) {
		Err(_) => Ok({ state, deliveries: [] })
		Ok(member) if state.accounts.to_list().any(|(_, id)| id == member) => Ok({
			state: { ..state, connections: state.connections.remove(connection) },
			deliveries: [],
		})
		Ok(_) => logout(state, connection)
	}
	logout : SessionState.State, U64 -> Try(SessionState.Output, SessionState.Err)
	logout = |state, connection| {
		member = state.connections.get(connection) ? |_| NoConnection
		out = Room.remove(state.room, member)?
		updated = {
			..state,
			accounts: Dict.from_list(state.accounts.to_list().keep_if(|(_, id)| id != member)),
			connections: state.connections.remove(connection),
			history: state.history.remove(member),
		}
		Ok(SessionState.emit(updated, out))
	}
}

account : SessionState.State, U64, Str, Str -> Try(SessionLifecycle.Attachment, SessionState.Err)
account = |state, connection, name, requested| {
	if name == "" or name.count_utf8_bytes() > 128 {
		return Err(InvalidAccount)
	}
	match state.accounts.get(name) {
		Ok(member) => resume(state, connection, member)
		Err(_) => create(state, connection, Account(name), requested)
	}
}

resume : SessionState.State, U64, U64 -> Try(SessionLifecycle.Attachment, SessionState.Err)
resume = |state, connection, member| {
	if state.connections.to_list().any(|(_, id)| id == member) {
		return Err(AlreadyAttached)
	}
	stored = state.room.members.get(member) ? |_| UnknownMember
	replay = SessionState.replay(state, member)?
	connections = state.connections.insert(connection, member)
	Ok({ state: { ..state, connections }, nick: stored.nick, replay })
}

create : SessionState.State, U64, SessionState.Owner, Str -> Try(SessionLifecycle.Attachment, SessionState.Err)
create = |state, connection, owner, nick| {
	if state.next_id == U64.highest {
		return Err(SessionLimit)
	}
	room = Room.add(state.room, state.next_id, nick)?
	accounts = match owner {
		Account(name) => state.accounts.insert(name, state.next_id)
		Transient => state.accounts
	}
	Ok({ state: { ..state, room, accounts, connections: state.connections.insert(connection, state.next_id), next_id: state.next_id + 1 }, nick, replay: [] })
}
