# irc

IRC building blocks for Roc.

## Irc

Parses and formats IRC lines (RFC 1459, RFC 2812), with IRCv3 message tags.

```roc
import irc.Irc

Irc.parse("@msgid=abc :nick!user@host PRIVMSG #roc :hello world\r\n")
# Ok({
#   tags: { "msgid": "abc" },
#   prefix: Prefix({ nick: "nick", user: "user", host: "host" }),
#   command: "PRIVMSG",
#   params: ["#roc", "hello world"],
# })

Irc.format({ tags: Dict.empty(), prefix: NoPrefix, command: "PRIVMSG", params: ["#roc", "hi there"] })
# "PRIVMSG #roc :hi there"
```

Commands are uppercased on parse, tag values are unescaped, and a trailing CR/LF is ignored.
`format` writes server tags before client-only `+` tags, and adds the `:` to the last param only when it needs one.
`Irc.input_too_long` checks a received line against the 4094-byte tag and 510-byte message limits.

### Modes

```roc
Irc.parse_modes("+o-v+b", ["nick", "other", "*!*@*"])
# [
#   { sign: Add, mode: 'o', arg: Arg("nick") },
#   { sign: Remove, mode: 'v', arg: Arg("other") },
#   { sign: Add, mode: 'b', arg: Arg("*!*@*") },
# ]

Irc.format_modes(changes)
# { modes: "+o-v+b", args: ["nick", "other", "*!*@*"] }
```

Modes that take an arg (`o h v b e I q a k`, and `l` when added) consume the next one, and a missing arg becomes `NoArg`.

### Chat history

Answers IRCv3 `CHATHISTORY` requests from stored messages, oldest first.

```roc
Irc.select_history(entries, "BEFORE", ["msgid=d"], 2)
# Ok({ entries: [b, c], complete: Bool.false })

Irc.select_history(entries, "BETWEEN", ["timestamp=2026-09-08T12:00:00.000Z", "msgid=e"], 50)
```

Each entry is `{ time, msg }`, with `time` in the server-time format (`2026-09-08T12:00:00.000Z`).
`LATEST`, `BEFORE`, `AFTER`, `AROUND` and `BETWEEN` work like in go-libs, and an unknown `msgid` selects nothing.
