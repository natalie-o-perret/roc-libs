## IRC building blocks: parse and format lines with IRCv3 tags (RFC 1459,
## RFC 2812), client/server sessions, a bouncer core, modes, history and transfers.
import Ctcp
import Dcc
import History
import Limits
import Line
import Modes
import Sasl
import Xdcc
import Client
import Server
import Bouncer
import Room
import ServerSessions

Irc :: [].{

	## `nick!user@host`, or just a server name in `nick`.
	Prefix : Line.Prefix

	## The command is uppercased on parse. The last param is the trailing one.
	Message : Line.Message

	ParseErr : Line.ParseErr

	## Parse one line. A trailing CR/LF is ignored.
	parse : Str -> Try(Message, ParseErr)
	parse = Line.parse

	## Format a message as a line, without CR/LF. Server tags come before
	## client-only `+` tags. The last param gets a `:` when it needs one.
	format : Message -> Str
	format = Line.format

	## Whether a received line is over the limits: 4094 bytes of tag data,
	## and 510 bytes for the rest, without CR/LF.
	input_too_long : Str -> Bool
	input_too_long = Limits.input_too_long

	## MODE changes: `Irc.Modes.parse("+o-v", ["nick", "other"])`, `Irc.Modes.format(changes)`.
	Modes : Modes

	## CHATHISTORY: `Irc.History.select(entries, "BEFORE", ["msgid=abc"], 50)`.
	History : History

	## SASL: `Irc.Sasl.plain(authzid, user, password)`, `Irc.Sasl.params(payload)`
	## for the AUTHENTICATE lines, `Irc.Sasl.read(buffer, param)` for the server's.
	Sasl : Sasl

	## `Irc.Ctcp.encode("ACTION", "waves")`, `Irc.Ctcp.decode(text)`.
	Ctcp : Ctcp

	## `Irc.Dcc.parse_send(args)`, `format_send`, `format_resume`, `format_accept`.
	Dcc : Dcc

	## `Irc.Xdcc.parse_pack(line)` for bot pack lists, `format_size`, `request(number)`.
	Xdcc : Xdcc

	## Pure registration, keepalive and nickname tracking. Transport stays outside.
	Client : Client

	## Authenticated downstream registration and local command dispatch.
	Server : Server

	## Single-network bouncer core with authenticated attachment and recent replay.
	Bouncer : Bouncer

	## One local shared channel with at most 12 registered users.
	Room : Room

	## Account-owned logical sessions, separate from transport connections.
	ServerSessions : ServerSessions
}

expect Irc.parse("@msgid=abc :nick!u@h privmsg #roc :hi there").map_ok(Irc.format) == Ok("@msgid=abc :nick!u@h PRIVMSG #roc :hi there")
expect Irc.Modes.format(Irc.Modes.parse("+o-v", ["nick", "other"])) == { modes: "+o-v", args: ["nick", "other"] }
expect Irc.Ctcp.decode(Irc.Ctcp.encode("VERSION", "")) == Ok({ command: "VERSION", args: "" })
expect Irc.input_too_long("PING x").not()
