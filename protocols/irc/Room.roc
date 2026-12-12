## A local single-channel server core, not a general ircd.
import Names
import RoomCommands
import RoomState
import Wire

Room :: [].{
	State : RoomState.State
	Output : RoomState.Output
	Err : RoomState.Err
	empty : State
	empty = { members: Dict.empty() }
	add : State, U64, Str -> Try(State, Err)
	add = |state, id, nick| {
		if !Names.nick(nick) or nick.count_utf8_bytes() > 24 {
			return Err(InvalidNick)
		}
		if state.members.len() >= 12 {
			return Err(RoomFull)
		}
		if state.members.contains(id) {
			return Err(NickInUse)
		}
		if state.members.to_list().any(|(_, member)| Names.key(member.nick) == Names.key(nick)) {
			return Err(NickInUse)
		}
		Ok({ members: state.members.insert(id, { nick, joined: False }) })
	}
	receive : State, U64, Str -> Try(Output, Err)
	receive = |state, id, text| {
		msg = Wire.read(text)?
		if msg.prefix != NoPrefix or !msg.tags.is_empty() {
			return Err(InvalidLine)
		}
		params = msg.params.map_with_index(|part, index| if (index == 0 and msg.command != "NICK" and Names.key(part) == "#roc") "#roc" else part)
		RoomCommands.read(state, id, msg.command, params)
	}
	remove : State, U64 -> Try(Output, Err)
	remove = |state, id| {
		updated = { members: state.members.remove(id) }
		deliveries = match state.members.get(id) {
			Ok(member) if member.joined => RoomState.broadcast(updated, RoomState.line(RoomState.source(member.nick), "QUIT", ["Disconnected"])?)
			_ => []
		}
		Ok({ state: updated, deliveries })
	}
}

room = { members: Dict.from_list([(1, { nick: "alice", joined: True }), (2, { nick: "bob", joined: True }), (3, { nick: "eve", joined: False })]) }

full = { members: Dict.from_list(List.repeat(0, 12).map_with_index(|_, id| (id, { nick: "n${id.to_str()}", joined: False }))) }

expect Room.add(Room.empty, 1, "alice").map_ok(|state| state.members.len()) == Ok(1)
expect Room.add(room, 4, "ALICE") == Err(NickInUse)
expect Room.add(room, 1, "other") == Err(NickInUse)
expect Room.add(Room.empty, 1, "bad nick") == Err(InvalidNick)
expect Room.add(Room.empty, 1, Str.repeat("a", 25)) == Err(InvalidNick)
expect Room.add(full, 99, "extra") == Err(RoomFull)
expect Room.add(full, 99, "bad nick") == Err(InvalidNick)
expect Room.receive(room, 1, "PRIVMSG #roc :hello").map_ok(|out| out.deliveries) == Ok([{ id: 2, line: ":alice!roc@localhost PRIVMSG #roc hello" }])
expect Room.receive(room, 1, "PRIVMSG #ROC :hello") == Room.receive(room, 1, "PRIVMSG #roc :hello")
expect Room.receive(room, 3, "NOTICE #roc :hello").map_ok(|out| out.deliveries) == Ok([])
expect Room.receive(room, 3, "PRIVMSG #roc :hello").map_ok(|out| out.deliveries.first().map_ok(|delivery| delivery.line)) == Ok(Ok(":irc.local 442 eve #roc :You are not on that channel"))
expect Room.receive(room, 3, "JOIN #roc").map_ok(|out| (out.state.members.get(3), out.deliveries.len())) == Ok((Ok({ nick: "eve", joined: True }), 5))
expect Room.receive(room, 1, "PART #roc").map_ok(|out| (out.state.members.get(1), out.deliveries.len())) == Ok((Ok({ nick: "alice", joined: False }), 2))
expect Room.receive(room, 1, "NICK next").map_ok(|out| out.state.members.get(1)) == Ok(Ok({ nick: "next", joined: True }))
expect Room.receive(room, 1, "NICK BOB").map_ok(|out| out.state) == Ok(room)
expect Room.receive(room, 99, "NAMES #roc") == Err(UnknownMember)
expect Room.receive(room, 1, "TOPIC #roc").map_ok(|out| out.deliveries.first().map_ok(|delivery| delivery.line)) == Ok(Ok(":irc.local 332 alice #roc :roc-libs local room"))
expect Room.receive(room, 1, ":admin PRIVMSG #roc :spoof") == Err(InvalidLine)
expect Room.receive(room, 1, "PRIVMSG #roc :${Str.repeat("x", 490)}") == Err(LineTooLong)
expect Room.remove(room, 1).map_ok(|out| (out.state.members.len(), out.deliveries)) == Ok((2, [{ id: 2, line: ":alice!roc@localhost QUIT Disconnected" }]))
expect Room.remove(room, 99).map_ok(|out| out.state) == Ok(room)
