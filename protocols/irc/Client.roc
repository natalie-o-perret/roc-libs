## A transport-free client session. Feed one line at a time, execute `send` in order.
import Names
import Wire

Client :: [].{
	Config : { nick : Str, user : Str, real_name : Str }
	State : { nick : Str, phase : [Registering, Ready, Closed] }
	Err : [InvalidConfig, InvalidLine, LineTooLong, NotReady, Closed]
	Output : { state : State, send : List(Str) }

	start : Config -> Try(Output, Err)
	start = |config| {
		_ = (if (Names.nick(config.nick) and config.user != "" and config.real_name != "") Ok({}) else Err(InvalidConfig))?
		nick = Wire.line("NICK", [config.nick]) ? |_| InvalidConfig
		user = Wire.line("USER", [config.user, "0", "*", config.real_name]) ? |_| InvalidConfig
		Ok({ state: { nick: config.nick, phase: Registering }, send: [nick, user] })
	}

	receive : State, Str -> Try(Output, Err)
	receive = |state, text| {
		_ = (if (state.phase == Closed) Err(Closed) else Ok({}))?
		msg = Wire.read(text)?
		match (msg.command, msg.params) {
			("PING", [token]) if token != "" => Ok({ state, send: [Wire.line("PONG", msg.params)?] })
			("PING", [first, second]) if first != "" and second != "" => Ok({ state, send: [Wire.line("PONG", msg.params)?] })
			("PING", _) => Err(InvalidLine)
			("001", [nick, ..]) if Names.nick(nick) => Ok({ state: { nick, phase: Ready }, send: [] })
			("001", _) => Err(InvalidLine)
			("ERROR", _) => Ok({ state: disconnect(state), send: [] })
			("NICK", [nick]) if Names.nick(nick) => {
				own = match msg.prefix {
					Prefix(source) => Names.key(source.nick) == Names.key(state.nick)
					NoPrefix => False
				}
				Ok({ state: if (own) { ..state, nick } else state, send: [] })
			}
			_ => Ok({ state, send: [] })
		}
	}

	send : State, Str, List(Str) -> Try(Str, Err)
	send = |state, command, params| if (state.phase == Ready) Wire.line(command, params) else Err(NotReady)

	disconnect : State -> State
	disconnect = |state| { ..state, phase: Closed }
}

config = { nick: "nick", user: "user", real_name: "Real Name" }

pending = { nick: "nick", phase: Registering }

ready = { nick: "nick", phase: Ready }

expect Client.start(config) == Ok({ state: pending, send: ["NICK nick", "USER user 0 * :Real Name"] })
expect Client.start({ ..config, nick: "bad nick" }) == Err(InvalidConfig)
expect Client.start({ ..config, user: "bad user" }) == Err(InvalidConfig)
expect Client.start({ ..config, real_name: "name\r\nOPER root" }) == Err(InvalidConfig)
expect Client.receive(pending, ":server 001 accepted :Welcome") == Ok({ state: { nick: "accepted", phase: Ready }, send: [] })
expect Client.receive(pending, "PING :hello world") == Ok({ state: pending, send: ["PONG :hello world"] })
expect Client.receive(ready, "PING one two") == Ok({ state: ready, send: ["PONG one two"] })
expect Client.receive(ready, "PING") == Err(InvalidLine)
expect Client.receive(ready, "PING :") == Err(InvalidLine)
expect Client.receive(ready, ":NiCK!u@h NICK next") == Ok({ state: { ..ready, nick: "next" }, send: [] })
expect Client.receive(ready, ":other!u@h NICK next") == Ok({ state: ready, send: [] })
expect Client.receive(ready, "ERROR :Closing") == Ok({ state: Client.disconnect(ready), send: [] })
expect Client.receive(Client.disconnect(ready), "PING x") == Err(Closed)
expect Client.send(pending, "JOIN", ["#c"]) == Err(NotReady)
expect Client.send(ready, "JOIN", ["#c"]) == Ok("JOIN #c")
expect Client.send(ready, "PRIVMSG", ["#c", "hello"]) == Ok("PRIVMSG #c hello")
expect Client.send(ready, "PRIVMSG", ["#c", "x\r\nQUIT"]) == Err(InvalidLine)
