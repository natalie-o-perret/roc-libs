## State and replies for the deliberately small local server.
import Wire

RoomState :: [].{
	State : { members : Dict(U64, { nick : Str, joined : Bool }) }
	Delivery : { id : U64, line : Str }
	Output : { state : State, deliveries : List(Delivery) }
	Err : [UnknownMember, NickInUse, InvalidNick, RoomFull, InvalidLine, LineTooLong]
	line : Str, Str, List(Str) -> Try(Str, Err)
	line = |prefix, command, params| {
		text = ":${prefix} ${Wire.line(command, params)?}"
		_ = Wire.read(text)?
		Ok(text)
	}
	source : Str -> Str
	source = |nick| "${nick}!roc@localhost"
	reply : State, U64, Str, List(Str) -> Try(List(Delivery), Err)
	reply = |state, id, code, params| {
		member = state.members.get(id) ? |_| UnknownMember
		Ok([{ id, line: line("irc.local", code, params.prepend(member.nick))? }])
	}
	broadcast : State, Str -> List(Delivery)
	broadcast = |state, text| state.members.to_list().keep_if(|(_, member)| member.joined).map(|(id, _)| { id, line: text })
}
