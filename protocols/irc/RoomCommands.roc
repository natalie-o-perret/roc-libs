import Names
import RoomState

RoomCommands :: [].{
	read : RoomState.State, U64, Str, List(Str) -> Try(RoomState.Output, RoomState.Err)
	read = |state, id, command, params| {
		member = state.members.get(id) ? |_| UnknownMember
		out = { state, deliveries: [] }
		reply = |code, args| RoomState.reply(state, id, code, args).map_ok(|deliveries| { state, deliveries })
		match (command, params) {
			("JOIN", ["#roc"]) if !member.joined => {
				updated = { members: state.members.insert(id, { ..member, joined: True }) }
				join = RoomState.line(RoomState.source(member.nick), "JOIN", ["#roc"])?
				names = names_reply(updated, id)?
				Ok({ state: updated, deliveries: RoomState.broadcast(updated, join).concat(names) })
			}
			("JOIN", ["#roc"]) => Ok(out)
			("PART", ["#roc", ..]) if member.joined => {
				line = RoomState.line(RoomState.source(member.nick), "PART", params)?
				Ok({ state: { members: state.members.insert(id, { ..member, joined: False }) }, deliveries: RoomState.broadcast(state, line) })
			}
			("PRIVMSG", ["#roc", text]) | ("NOTICE", ["#roc", text]) if member.joined and text != "" => {
				line = RoomState.line(RoomState.source(member.nick), command, ["#roc", text])?
				Ok({ state, deliveries: RoomState.broadcast(state, line).keep_if(|delivery| delivery.id != id) })
			}
			("NOTICE", _) => Ok(out)
			("PRIVMSG", ["#roc", ""]) => reply("412", ["No text to send"])
			("PRIVMSG", ["#roc", _]) | ("PART", ["#roc", ..]) => reply("442", ["#roc", "You are not on that channel"])
			("NAMES", ["#roc"]) => names_reply(state, id).map_ok(|deliveries| { state, deliveries })
			("TOPIC", ["#roc"]) => reply("332", ["#roc", "roc-libs local room"])
			("NICK", [nick]) => rename(state, id, nick)
			("JOIN", _) | ("PART", _) | ("NAMES", _) | ("TOPIC", _) => reply("403", ["#roc", "Only #roc is supported"])
			("PRIVMSG", _) => reply("401", ["*", "Use #roc and a message"])
			_ => reply("421", [command, "Unknown command"])
		}
	}
}

names_reply : RoomState.State, U64 -> Try(List(RoomState.Delivery), RoomState.Err)
names_reply = |state, id| {
	names = Str.join_with(state.members.to_list().keep_if(|(_, member)| member.joined).map(|(_, member)| member.nick), " ")
	first = RoomState.reply(state, id, "353", ["=", "#roc", names])?
	last = RoomState.reply(state, id, "366", ["#roc", "End of /NAMES list"])?
	Ok(first.concat(last))
}

rename : RoomState.State, U64, Str -> Try(RoomState.Output, RoomState.Err)
rename = |state, id, nick| {
	member = state.members.get(id) ? |_| UnknownMember
	valid = Names.nick(nick) and nick.count_utf8_bytes() <= 24
	used = state.members.to_list().any(|(other, value)| other != id and Names.key(value.nick) == Names.key(nick))
	if !valid or used {
		deliveries = RoomState.reply(state, id, if (valid) "433" else "432", [nick, "Nickname unavailable"])?
		return Ok({ state, deliveries })
	}
	line = RoomState.line(RoomState.source(member.nick), "NICK", [nick])?
	deliveries = if (member.joined) RoomState.broadcast(state, line) else [{ id, line }]
	Ok({ state: { members: state.members.insert(id, { ..member, nick }) }, deliveries })
}
