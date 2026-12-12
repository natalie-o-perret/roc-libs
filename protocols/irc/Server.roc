## Authenticated registration and command dispatch, not a complete ircd.
import Names
import Registration
import Wire

Server :: [].{
	State : Registration.State
	Output : Registration.Output
	Err : Registration.Err
	start : Str -> Try(State, Err)
	start = |server| {
		valid = Str.to_utf8(server).all(
			|byte| (byte >= 'a' and byte <= 'z')
				or (byte >= 'A' and byte <= 'Z')
				or (byte >= '0' and byte <= '9')
				or byte == '.' or byte == '-',
		)
		if server == "" or server.count_utf8_bytes() > 63 or !valid {
			return Err(InvalidConfig)
		}
		Ok({ server, nick: "", user: "", phase: Registering, auth: Unverified, cap_pending: False })
	}

	authorise : State, Bool -> Try(Output, Err)
	authorise = Registration.authorise
	reply : State, Str, List(Str) -> Try(Str, Err)
	reply = Registration.reply

	receive : State, Str -> Try(Output, Err)
	receive = |state, text| {
		if state.phase == Closed {
			return Err(Closed)
		}
		msg = Wire.read(text)?
		if msg.prefix != NoPrefix {
			return Err(InvalidLine)
		}
		out = Registration.output(state)
		match (msg.command, msg.params) {
			("QUIT", _) => Ok({ ..out, state: { ..state, phase: Closed } })
			("PING", [token]) if token != "" => Ok({ ..out, send: [Wire.line("PONG", [token])?] })
			("PING", _) => Err(InvalidLine)
			("PONG", _) => Ok(out)
			("CAP", params) => Registration.cap(state, params)
			("PASS", _) | ("USER", _) if state.phase == Ready => Ok({ ..out, send: [reply(state, "462", ["Already registered"])?] })
			("PASS", [password]) if state.auth != Pending => Ok({ ..out, state: { ..state, auth: Pending }, auth: Verify(password) })
			("PASS", _) => Err(InvalidLine)
			("NICK", [nick]) if !Names.nick(nick) => Ok({ ..out, send: [reply(state, "432", [nick, "Erroneous nickname"])?] })
			("NICK", [nick]) if state.phase != Ready => Registration.finish({ ..state, nick })
			("USER", [user, _, _, _]) if state.phase != Ready and user != "" => Registration.finish({ ..state, user })
			_ if state.phase != Ready => Ok({ ..out, send: [reply(state, "451", ["Not registered"])?] })
			_ if ["JOIN", "PART", "PRIVMSG", "NOTICE", "NICK", "TOPIC", "NAMES", "WHO", "WHOIS", "MODE", "AWAY"].contains(msg.command) => Ok({ ..out, forward: [Wire.line(msg.command, msg.params)?] })
			_ => Ok({ ..out, send: [reply(state, "421", [msg.command, "Unknown command"])?] })
		}
	}
}

initial = { server: "bouncer.local", nick: "", user: "", phase: Registering, auth: Unverified, cap_pending: False }

pending = { ..initial, nick: "nick", user: "user", auth: Pending }

ready = { ..pending, auth: Verified, phase: Ready }

expect Server.start("bad\r\nname") == Err(InvalidConfig)
expect Server.start("") == Err(InvalidConfig)
expect Server.start("bouncer.local") == Ok(initial)
expect Server.receive(initial, "PASS secret").map_ok(|out| (out.state.auth, out.auth, out.send, out.forward)) == Ok((Pending, Verify("secret"), [], []))
expect Server.authorise(initial, True) == Err(InvalidPhase)
expect Server.authorise(pending, False).map_ok(|out| (out.state.phase, out.forward, out.send)) == Ok((Closed, [], ["ERROR :Access denied"]))
expect Server.authorise(pending, True).map_ok(|out| (out.state.phase, out.send.len())) == Ok((Ready, 2))
expect Server.receive(initial, "NICK nick").map_ok(|out| out.state.nick) == Ok("nick")
expect Server.receive(initial, "USER user 0 * :Real Name").map_ok(|out| out.state.user) == Ok("user")
expect Server.receive(initial, "PRIVMSG #c :secret").map_ok(|out| (out.forward, out.send)) == Ok(([], [":bouncer.local 451 * :Not registered"]))
expect Server.receive(pending, "JOIN #c").map_ok(|out| out.forward) == Ok([])
expect Server.receive(pending, "PASS again") == Err(InvalidLine)
expect Server.receive(ready, "PASS again").map_ok(|out| out.auth) == Ok(NoAuth)
expect Server.receive(ready, "QUIT :gone").map_ok(|out| (out.state.phase, out.forward)) == Ok((Closed, []))
expect Server.receive(ready, "PING :hello world").map_ok(|out| out.send) == Ok(["PONG :hello world"])
expect Server.receive(ready, ":admin PRIVMSG #c :spoof") == Err(InvalidLine)
expect Server.receive(ready, "@time=spoof;+tag=x PRIVMSG #c :hello").map_ok(|out| out.forward) == Ok(["PRIVMSG #c hello"])
expect Server.receive(ready, "OPER admin secret").map_ok(|out| out.forward) == Ok([])
expect Server.receive(ready, "CAP LS 302").map_ok(|out| out.send) == Ok([":bouncer.local CAP nick LS :"])
expect Server.receive(ready, "CAP REQ :server-time").map_ok(|out| out.send) == Ok([":bouncer.local CAP nick NAK server-time"])
expect Server.receive({ ..pending, cap_pending: True }, "CAP END").map_ok(|out| out.state.phase) == Ok(Registering)
expect Server.authorise({ ..pending, cap_pending: True }, True).map_ok(|out| out.state.phase) == Ok(Registering)
expect Server.receive({ ..pending, auth: Verified, cap_pending: True }, "CAP END").map_ok(|out| out.state.phase) == Ok(Ready)
expect Server.receive({ ..ready, phase: Closed }, "PING token") == Err(Closed)
expect Server.reply({ ..ready, nick: Str.repeat("n", 500) }, "001", ["Welcome"]) == Err(LineTooLong)
