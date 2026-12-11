## One upstream, one downstream and bounded recent history. No transport effects.
# shortcut: recent incoming replay has no delivery cursor, add tracking before promising lossless or exactly-once history.
import BouncerDown
import BouncerState
import Client
import Line
import Relay
import Server
import Wire

Bouncer :: [].{
	State : BouncerState.State
	Output : BouncerState.Output
	Err : BouncerState.Err
	start : Client.Config, Str, U64 -> Try(Output, Err)
	start = |config, server, limit| {
		_ = Server.start(server)?
		client = Client.start(config)?
		state = { upstream: client.state, downstream: Detached, server, channels: Dict.empty(), history: [], limit }
		Ok({ ..BouncerState.output(state), upstream: client.send })
	}

	attach : State -> Try(Output, Err)
	attach = |state| {
		_ = (if (state.downstream == Detached) Ok({}) else Err(AlreadyAttached))?
		_ = (if (state.upstream.phase == Ready) Ok({}) else Err(NotReady))?
		Ok(BouncerState.output({ ..state, downstream: Attached(Server.start(state.server)?) }))
	}
	detach : State -> State
	detach = |state| { ..state, downstream: Detached }

	downstream : State, Str -> Try(Output, Err)
	downstream = |state, text| match state.downstream {
		Detached => Err(NoDownstream)
		Attached(session) => BouncerDown.apply(state, Server.receive(session, text)?)
	}
	authorise : State, Bool -> Try(Output, Err)
	authorise = |state, accepted| match state.downstream {
		Detached => Err(NoDownstream)
		Attached(session) => BouncerDown.apply(state, Server.authorise(session, accepted)?)
	}

	upstream : State, Str -> Try(Output, Err)
	upstream = |state, text| {
		client = Client.receive(state.upstream, text)?
		if client.state.phase == Closed {
			return Ok(disconnect(state))
		}
		msg = Wire.read(text)?
		plain = Line.format({ ..msg, tags: Dict.empty() })
		history = if (Relay.chat(msg)) state.history.append(plain).take_last(state.limit) else state.history
		channels = Relay.track(state.channels, state.upstream.nick, msg)
		active = match state.downstream {
			Attached(session) => session.phase == Ready
			Detached => False
		}
		downstream_state = match state.downstream {
			Attached(session) => Attached({ ..session, nick: if (active) client.state.nick else session.nick })
			Detached => Detached
		}
		updated = { ..state, upstream: client.state, downstream: downstream_state, history, channels }
		visible = !["PING", "PONG", "CAP", "AUTHENTICATE", "001"].contains(msg.command)
		Ok({ ..BouncerState.output(updated), upstream: client.send, downstream: if (active and visible) [plain] else [] })
	}
	disconnect : State -> Output
	disconnect = |state| { ..BouncerState.output({ ..detach(state), upstream: Client.disconnect(state.upstream), channels: Dict.empty() }), downstream: if (state.downstream != Detached) ["ERROR :Upstream disconnected"] else [], close: state.downstream != Detached }
}

base = { upstream: { nick: "nick", phase: Ready }, downstream: Detached, server: "bouncer.local", channels: Dict.from_list([("#roc", "#Roc")]), history: [], limit: 2 }

session = { server: "bouncer.local", nick: "local", user: "user", phase: Registering, auth: Pending, cap_pending: False }

pending = { ..base, downstream: Attached(session) }

active = { ..base, downstream: Attached({ ..session, nick: "nick", phase: Ready, auth: Verified }) }

chat = ":other!u@h PRIVMSG #Roc hello"

expect Bouncer.start({ nick: "nick", user: "user", real_name: "Name" }, "bouncer.local", 2).map_ok(|out| (out.state.upstream.phase, out.upstream)) == Ok((Registering, ["NICK nick", "USER user 0 * Name"]))
expect Bouncer.attach({ ..base, upstream: { ..base.upstream, phase: Registering } }) == Err(NotReady)
expect Bouncer.attach(active) == Err(AlreadyAttached)
expect Bouncer.downstream(base, "JOIN #c") == Err(NoDownstream)
expect Bouncer.authorise(base, True) == Err(NoDownstream)
expect Bouncer.authorise(pending, False).map_ok(|out| (out.close, out.state.downstream, out.upstream)) == Ok((True, Detached, []))
expect Bouncer.authorise(pending, True).map_ok(|out| (out.downstream.first(), out.downstream.len(), out.upstream)) == Ok((Ok(":bouncer.local 001 nick :Welcome to the bouncer"), 3, ["NAMES #Roc", "TOPIC #Roc"]))
expect Bouncer.detach(active) == base
expect Bouncer.downstream(active, "QUIT :gone").map_ok(|out| (out.close, out.upstream, out.state.upstream)) == Ok((True, [], base.upstream))
expect Bouncer.downstream(pending, "PRIVMSG #c :secret").map_ok(|out| out.upstream) == Ok([])
expect Bouncer.upstream(base, "PING token").map_ok(|out| (out.upstream, out.downstream)) == Ok((["PONG token"], []))
expect Bouncer.upstream(pending, chat).map_ok(|out| (out.downstream, out.state.history)) == Ok(([], [chat]))
expect Bouncer.upstream(active, "@time=ignored ${chat}").map_ok(|out| out.downstream) == Ok([chat])
expect Bouncer.upstream({ ..base, history: [chat, chat] }, chat).map_ok(|out| out.state.history.len()) == Ok(2)
expect Bouncer.upstream({ ..base, limit: 0 }, chat).map_ok(|out| out.state.history) == Ok([])
expect Bouncer.upstream(active, ":NiCK!u@h NICK next").map_ok(|out| (out.state.upstream.nick, out.state.downstream)) == Ok(("next", Attached({ ..session, nick: "next", phase: Ready, auth: Verified })))
expect Bouncer.upstream(active, "ERROR :reason").map_ok(|out| (out.close, out.state.upstream.phase, out.state.channels, out.downstream)) == Ok((True, Closed, Dict.empty(), ["ERROR :Upstream disconnected"]))
expect Bouncer.upstream(active, "CAP nick LS :sasl").map_ok(|out| out.downstream) == Ok([])
