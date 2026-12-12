import Room
import RoomState
import Line

SessionState :: [].{
	Owner : [Transient, Account(Str)]
	State : { room : Room.State, accounts : Dict(Str, U64), connections : Dict(U64, U64), history : Dict(U64, List(Str)), next_id : U64 }
	Err : [UnknownMember, NickInUse, InvalidNick, RoomFull, InvalidLine, LineTooLong, AlreadyAttached, NoConnection, SessionLimit, InvalidAccount]
	Output : { state : State, deliveries : List(RoomState.Delivery) }
	empty : State
	empty = { room: Room.empty, accounts: Dict.empty(), connections: Dict.empty(), history: Dict.empty(), next_id: 0 }

	emit : State, Room.Output -> Output
	emit = |state, out| {
		persistent = state.accounts.to_list().map(|(_, member)| member)
		history = out.deliveries.fold(
			state.history,
			|logs, item| {
				chat = Line.parse(item.line).map_ok(|msg| ["PRIVMSG", "NOTICE"].contains(msg.command)).ok_or(False)
				if (chat and persistent.contains(item.id)) logs.insert(
					item.id,
					logs.get(item.id)
						.ok_or([])
						.append(item.line)
						.take_last(100),
				) else logs
			},
		)
		deliveries = out.deliveries.fold(
			[],
			|sent, item| match state.connections.to_list().find_first(|(_, member)| member == item.id) {
				Ok((connection, _)) => sent.append({ id: connection, line: item.line })
				Err(_) => sent
			},
		)
		{ state: { ..state, room: out.state, history }, deliveries }
	}

	replay : State, U64 -> Try(List(Str), Err)
	replay = |state, member| {
		stored = state.room.members.get(member) ? |_| UnknownMember
		joined = if stored.joined {
			join = RoomState.line(RoomState.source(stored.nick), "JOIN", ["#roc"])?
			names = Room.receive(state.room, member, "NAMES #roc")?
			topic = Room.receive(state.room, member, "TOPIC #roc")?
			[join]
				.concat(names.deliveries.map(|item| item.line))
				.concat(topic.deliveries.map(|item| item.line))
		} else []
		Ok(joined.concat(state.history.get(member).ok_or([])))
	}
}
