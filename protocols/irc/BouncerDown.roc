import BouncerState
import Relay
import Server

BouncerDown :: [].{
	apply : BouncerState.State, Server.Output -> Try(BouncerState.Output, BouncerState.Err)
	apply = |state, result| {
		out = BouncerState.output(state)
		previously_ready = match state.downstream {
			Attached(session) => session.phase == Ready
			Detached => False
		}
		match result.state.phase {
			Closed => Ok({ ..out, state: { ..state, downstream: Detached }, downstream: result.send, close: True })
			Ready if !previously_ready => {
				_ = (if (state.upstream.phase == Ready) Ok({}) else Err(NotReady))?
				session = { ..result.state, nick: state.upstream.nick }
				replay = Relay.replay(session, state.channels, state.history)?
				Ok({ ..out, state: { ..state, downstream: Attached(session) }, upstream: replay.upstream, downstream: replay.downstream })
			}
			_ => Ok({ ..out, state: { ..state, downstream: Attached(result.state) }, upstream: result.forward, downstream: result.send, auth: result.auth })
		}
	}
}
