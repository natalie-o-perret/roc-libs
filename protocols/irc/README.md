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
# Ok({ entries: [b, c], complete: False })

Irc.select_history(entries, "BETWEEN", ["timestamp=2026-09-08T12:00:00.000Z", "msgid=e"], 50)
```

Each entry is `{ time, msg }`, with `time` in the server-time format (`2026-09-08T12:00:00.000Z`).
`LATEST`, `BEFORE`, `AFTER`, `AROUND` and `BETWEEN` work like in go-libs, and an unknown `msgid` selects nothing.

### SASL

The PLAIN and EXTERNAL payloads, and the base64 `AUTHENTICATE` chunks both ways (IRCv3 SASL).

```roc
Irc.authenticate_params(Irc.sasl_plain("", "jilles", "sesame"))
# ["AGppbGxlcwBzZXNhbWU="], one AUTHENTICATE line each

match Irc.read_authenticate(buffer, param) {
    More(next) => # keep `next`, more chunks are coming
    Done(challenge) => # the whole server challenge, decoded
    Abort => # send AUTHENTICATE *
}
```

Payloads are split into 400-character chunks, with a final `+` when the last one is exactly 400.
It uses `Base64` from the `data` package, so `irc` depends on `../../data`.

### CTCP and DCC

```roc
Irc.ctcp_encode("ACTION", "waves")       # "\u(0001)ACTION waves\u(0001)"
Irc.ctcp_decode(trailing)                # Ok({ command: "DCC", args: "SEND ..." })

Irc.parse_dcc_send("file.txt 3232235777 1234 102400")
# Ok({ filename: "file.txt", host: "192.168.1.1", port: 1234, size: 102400, mode: Active })
```

`parse_dcc_send` takes the IPv4 address as a number or an address as text, quoted filenames with spaces, and port `0` or a 5th token as passive DCC (`Passive(token)`).
`format_dcc_send`, `format_dcc_resume` and `format_dcc_accept` write the args back.
