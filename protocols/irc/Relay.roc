## Keep confirmed self joins. Refresh NAMES/TOPIC from upstream on each attach.
import Line
import Names
import Server
import Wire

Relay :: [].{
	track : Dict(Str, Str), Str, Line.Message -> Dict(Str, Str)
	track = |channels, nick, msg| {
		own = match msg.prefix {
			Prefix(source) => Names.key(source.nick) == Names.key(nick)
			NoPrefix => False
		}
		match (msg.command, msg.params) {
			("JOIN", [channel, ..]) if own and Names.channel(channel) => channels.insert(Names.key(channel), channel)
			("PART", [channel, ..]) if own => channels.remove(Names.key(channel))
			("KICK", [channel, victim, ..]) if Names.key(victim) == Names.key(nick) => channels.remove(Names.key(channel))
			("QUIT", _) if own => Dict.empty()
			_ => channels
		}
	}

	replay : Server.State, Dict(Str, Str), List(Str) -> Try({ downstream : List(Str), upstream : List(Str) }, Server.Err)
	replay = |session, channels, history| {
		initial = { downstream: [Server.reply(session, "001", ["Welcome to the bouncer"])?, Server.reply(session, "376", ["End of /MOTD command"])?], upstream: [] }
		channels.keys().fold(
			Ok(initial),
			|result, key| {
				out = result?
				channel = channels.get(key).ok_or("")
				join = ":${session.nick}!bouncer@${session.server} ${Wire.line("JOIN", [channel])?}"
				_ = Wire.read(join)?
				Ok({ downstream: out.downstream.append(join), upstream: out.upstream.concat([Wire.line("NAMES", [channel])?, Wire.line("TOPIC", [channel])?]) })
			},
		).map_ok(|out| { ..out, downstream: out.downstream.concat(history) })
	}

	chat : Line.Message -> Bool
	chat = |msg| ["PRIVMSG", "NOTICE"].contains(msg.command) and msg.params.len() == 2 and msg.prefix != NoPrefix
}

message = |command, params| { command, params, prefix: Prefix({ nick: "NiCK", user: "u", host: "h" }), tags: Dict.empty() }

expect Relay.track(Dict.empty(), "nick", message("JOIN", ["#Roc"])) == Dict.from_list([("#roc", "#Roc")])
expect Relay.track(Dict.from_list([("#roc", "#Roc"), ("#other", "#other")]), "nick", message("PART", ["#ROC"])) == Dict.from_list([("#other", "#other")])
expect Relay.track(Dict.from_list([("#roc", "#roc")]), "nick", message("KICK", ["#roc", "NICK", "reason"])) == Dict.empty()
expect Relay.track(Dict.from_list([("#roc", "#roc")]), "other", message("PART", ["#roc"])) == Dict.from_list([("#roc", "#roc")])
expect Relay.chat(message("PRIVMSG", ["nick", "hello"]))
expect !Relay.chat(message("PRIVMSG", ["nick"]))
expect Relay.track(Dict.from_list([("#roc", "#roc")]), "nick", message("QUIT", ["bye"])) == Dict.empty()
expect Relay.track(Dict.empty(), "nick", message("JOIN", ["0"])) == Dict.empty()
