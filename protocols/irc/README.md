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
