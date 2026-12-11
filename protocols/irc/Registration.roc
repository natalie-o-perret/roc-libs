## A downstream registration. Password verification belongs to the caller.
import Wire

Registration :: [].{
	State : { server : Str, nick : Str, user : Str, phase : [Registering, Ready, Closed], auth : [Unverified, Pending, Verified], cap_pending : Bool }
	Err : [InvalidConfig, InvalidLine, LineTooLong, InvalidPhase, Closed]
	Output : { state : State, send : List(Str), forward : List(Str), auth : [NoAuth, Verify(Str)] }
	output : State -> Output
	output = |state| { state, send: [], forward: [], auth: NoAuth }

	reply : State, Str, List(Str) -> Try(Str, Err)
	reply = |state, command, params| {
		nick = if (state.nick == "") "*" else state.nick
		line = ":${state.server} ${Wire.line(command, params.prepend(nick))?}"
		_ = Wire.read(line)?
		Ok(line)
	}

	finish : State -> Try(Output, Err)
	finish = |state| if state.phase != Ready and state.auth == Verified and state.nick != "" and state.user != "" and !state.cap_pending {
		Ok({ ..output({ ..state, phase: Ready }), send: [reply(state, "001", ["Welcome to the session"])?, reply(state, "376", ["End of /MOTD command"])?] })
	} else Ok(output(state))

	authorise : State, Bool -> Try(Output, Err)
	authorise = |state, accepted| {
		_ = (if (state.auth == Pending and state.phase == Registering) Ok({}) else Err(InvalidPhase))?
		if (accepted) finish({ ..state, auth: Verified }) else Ok({ ..output({ ..state, phase: Closed, auth: Unverified }), send: ["ERROR :Access denied"] })
	}

	cap : State, List(Str) -> Try(Output, Err)
	cap = |state, params| {
		match params {
			["LS", ..] => Ok({ ..output({ ..state, cap_pending: state.phase != Ready }), send: [reply(state, "CAP", ["LS", ""])?] })
			["LIST"] => Ok({ ..output(state), send: [reply(state, "CAP", ["LIST", ""])?] })
			["REQ", wanted] => Ok({ ..output({ ..state, cap_pending: state.phase != Ready }), send: [reply(state, "CAP", ["NAK", wanted])?] })
			["END"] => finish({ ..state, cap_pending: False })
			_ => Ok({ ..output(state), send: [reply(state, "410", ["Invalid CAP command"])?] })
		}
	}
}
