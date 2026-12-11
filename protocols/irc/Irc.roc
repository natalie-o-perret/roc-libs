## IRC building blocks: parse and format lines with IRCv3 tags
## (RFC 1459, RFC 2812), line limits, MODE changes, chat history and SASL.
import History
import Limits
import Line
import Modes
import Reference
import Sasl

Irc :: [].{

	## `nick!user@host`, or just a server name in `nick`.
	Prefix : Line.Prefix

	## The command is uppercased on parse. The last param is the trailing one.
	Message : Line.Message

	ParseErr : Line.ParseErr

	## One change from a MODE line, like the `+o nick` in `+o-v nick other`.
	ModeChange : Modes.Change

	## A stored message, with its `time` in the IRCv3 server-time format.
	HistoryEntry : Reference.Entry

	HistoryErr : History.Err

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

	## Split a mode string and its args into changes. Modes that take an arg
	## (`o h v b e I q a k`, and `l` when added) consume the next one.
	## Missing args become `NoArg`.
	parse_modes : Str, List(Str) -> List(ModeChange)
	parse_modes = Modes.parse

	## The reverse of [parse_modes]: a sign only where it changes, args in order.
	format_modes : List(ModeChange) -> { modes : Str, args : List(Str) }
	format_modes = Modes.format

	## Answer a CHATHISTORY request from `entries`, oldest first. `complete`
	## says whether nothing was cut by `limit`.
	select_history : List(HistoryEntry), Str, List(Str), U64 -> Try({ entries : List(HistoryEntry), complete : Bool }, HistoryErr)
	select_history = History.select

	## SASL PLAIN and EXTERNAL payloads, to pass to [authenticate_params].
	sasl_plain : Str, Str, Str -> List(U8)
	sasl_plain = Sasl.plain
	sasl_external : Str -> List(U8)
	sasl_external = Sasl.external

	## The params of the AUTHENTICATE lines for a payload, 400 characters each.
	authenticate_params : List(U8) -> List(Str)
	authenticate_params = Sasl.params

	## Collect the server's AUTHENTICATE params: `More(buffer)` until the
	## challenge is whole, then `Done(bytes)`, or `Abort` when it's malformed.
	read_authenticate : Str, Str -> [More(Str), Done(List(U8)), Abort]
	read_authenticate = Sasl.read
}

expect Irc.parse("@msgid=abc :nick!u@h privmsg #roc :hi there").map_ok(Irc.format) == Ok("@msgid=abc :nick!u@h PRIVMSG #roc :hi there")
expect Irc.format_modes(Irc.parse_modes("+o-v", ["nick", "other"])) == { modes: "+o-v", args: ["nick", "other"] }
expect Irc.input_too_long("PING x").not()
