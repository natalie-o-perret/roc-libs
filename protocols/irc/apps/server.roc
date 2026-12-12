app [main!] {
	irc: "../main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import pf.Duration
import pf.Monotonic
import pf.Stdout
import pf.Tcp
import irc.Irc
import ServerPeers
import ServerAuth
import Settings

main! = |args| match Settings.words(args)? {
	[port] => {
		auth = ServerAuth.read!({})?
		listener = Tcp.listen!("127.0.0.1", U16.from_str(port) ? |_| InvalidPort, Duration.seconds(2))?
		_ = Stdout.line!("LISTEN ${listener.local_port!()?.to_str()}")?
		loop!(listener, auth)
	}
	_ => Err(Usage("server <port>, use 0 for an ephemeral loopback port"))
}

loop! : Tcp.Listener, ServerAuth.Config => Try({}, _)
loop! = |listener, auth| {
	var $state = { sessions: Irc.ServerSessions.empty, peers: Dict.empty() }
	var $next_id = 0.U64
	while True {
		ticked = ServerPeers.tick!($state, $state.peers.keys(), auth)?
		$state = ticked
		match listener.accept!({ accept_timeout: After(Duration.millis(5)), io_timeout: Duration.seconds(2) }) {
			Ok(connection) if ticked.peers.len() < 12 => {
				if $next_id == U64.highest {
					return Err(ConnectionLimit)
				}
				now = Monotonic.now!()
				peer = { connection: connection.with_line_limit(4608), session: Irc.Server.start("irc.local")?, owner: Transient, accepted: now, active: now, ping: False }
				$state = { ..ticked, peers: ticked.peers.insert($next_id, peer) }
				$next_id = $next_id + 1
			}
			Ok(connection) => {
				_ = connection.write_utf8!("ERROR :Server full\r\n") ?? {}
			}
			Err(TcpErr(TimedOut)) => {}
			Err(err) => {
				return Err(err)
			}
		}
	}
}
