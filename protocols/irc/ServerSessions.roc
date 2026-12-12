## Authenticated owners outlive sockets. The caller verifies account credentials.
# shortcut: replay is bounded recent history without delivery cursors, add acknowledgements before promising exactly-once delivery.
import Room
import SessionLifecycle
import SessionState

ServerSessions :: [].{
	State : SessionState.State
	Owner : SessionState.Owner
	Err : SessionState.Err
	Output : SessionState.Output
	empty : State
	empty = SessionState.empty
	attach : State, U64, Owner, Str -> Try({ state : State, nick : Str, replay : List(Str) }, Err)
	attach = SessionLifecycle.attach
	detach : State, U64 -> Try(Output, Err)
	detach = SessionLifecycle.detach
	logout : State, U64 -> Try(Output, Err)
	logout = SessionLifecycle.logout
	receive : State, U64, Str -> Try(Output, Err)
	receive = |state, connection, text| {
		member = state.connections.get(connection) ? |_| NoConnection
		out = Room.receive(state.room, member, text)?
		Ok(SessionState.emit(state, out))
	}
}

pair = {
	room: { members: Dict.from_list([(0, { nick: "alice", joined: True }), (1, { nick: "bob", joined: True })]) },
	accounts: Dict.from_list([("a", 0), ("b", 1)]),
	connections: Dict.from_list([(10, 0), (20, 1)]),
	history: Dict.empty(),
	next_id: 2,
}

offline = { ..pair, connections: Dict.from_list([(20, 1)]) }

chat = ":bob!roc@localhost PRIVMSG #roc hello"

expect ServerSessions.attach(ServerSessions.empty, 10, Account("a"), "alice").map_ok(|out| (out.state.accounts.get("a"), out.state.connections.get(10), out.nick)) == Ok((Ok(0), Ok(0), "alice"))
expect ServerSessions.attach(pair, 30, Account("a"), "different") == Err(AlreadyAttached)
expect ServerSessions.attach(pair, 10, Account("other"), "different") == Err(AlreadyAttached)
expect ServerSessions.attach(pair, 10, Account(""), "different") == Err(AlreadyAttached)
expect ServerSessions.attach(ServerSessions.empty, 1, Account(""), "alice") == Err(InvalidAccount)
expect ServerSessions.detach(pair, 10) == Ok({ state: offline, deliveries: [] })
expect ServerSessions.detach(offline, 10) == Ok({ state: offline, deliveries: [] })
expect ServerSessions.attach(offline, 30, Account("other"), "alice") == Err(NickInUse)
expect ServerSessions.attach(offline, 30, Account("a"), "different").map_ok(|out| (out.nick, out.replay.len(), out.replay.first(), out.state.connections.get(30))) == Ok(("alice", 4, Ok(":alice!roc@localhost JOIN #roc"), Ok(0)))
expect ServerSessions.receive(offline, 10, "PRIVMSG #roc x") == Err(NoConnection)
expect ServerSessions.receive(offline, 20, "PRIVMSG #roc hello").map_ok(|out| (out.deliveries, out.state.history.get(0))) == Ok(([], Ok([chat])))
expect ServerSessions.receive(pair, 20, "PRIVMSG #roc hello").map_ok(|out| out.deliveries) == Ok([{ id: 10, line: chat }])
expect ServerSessions.receive({ ..offline, history: Dict.from_list([(0, List.repeat(chat, 100))]) }, 20, "PRIVMSG #roc hello").map_ok(|out| out.state.history.get(0).map_ok(List.len)) == Ok(Ok(100))
expect ServerSessions.receive(offline, 20, "PING token").map_ok(|out| out.state.history) == Ok(Dict.empty())
expect ServerSessions.logout(pair, 10).map_ok(|out| (out.state.accounts.contains("a"), out.state.room.members.contains(0), out.deliveries)) == Ok((False, False, [{ id: 20, line: ":alice!roc@localhost QUIT Disconnected" }]))
expect ServerSessions.logout(pair, 99) == Err(NoConnection)
expect ServerSessions.detach({ ..pair, accounts: Dict.empty() }, 10).map_ok(|out| out.state.room.members.contains(0)) == Ok(False)
expect ServerSessions.attach({ ..ServerSessions.empty, next_id: U64.highest }, 1, Transient, "alice") == Err(SessionLimit)
expect ServerSessions.receive(offline, 20, "NICK robert").map_ok(|out| out.state.room.members.get(1)) == Ok(Ok({ nick: "robert", joined: True }))
expect ServerSessions.receive(offline, 20, "PRIVMSG #other hello").map_ok(|out| out.state.history) == Ok(Dict.empty())
expect ServerSessions.attach({ ..offline, history: Dict.from_list([(0, [chat])]) }, 10, Account("new"), "charlie").map_ok(|out| out.replay) == Ok([])
expect ServerSessions.logout({ ..pair, history: Dict.from_list([(0, [chat]), (1, [chat])]) }, 10).map_ok(|out| out.state.history) == Ok(Dict.from_list([(1, [chat])]))
expect ServerSessions.receive({ ..offline, history: Dict.from_list([(0, List.repeat(chat, 99).prepend(":bob!roc@localhost PRIVMSG #roc evicted"))]) }, 20, "PRIVMSG #roc hello").map_ok(|out| out.state.history.get(0)) == Ok(Ok(List.repeat(chat, 100)))
