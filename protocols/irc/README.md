# irc

IRC building blocks for Roc.

## Irc

Parses and formats IRC lines (RFC 1459, RFC 2812), with IRCv3 message tags.
The rest lives in namespaces under `Irc`: `Irc.Modes`, `Irc.History`, `Irc.Sasl`, `Irc.Ctcp`, `Irc.Dcc` and `Irc.Xdcc`.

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

### Client session

`Irc.Client` is a pure session, not a TCP client:

```roc
session = Irc.Client.start({ nick: "nick", user: "user", real_name: "Real Name" })?
# session.send: NICK and USER lines, without CRLF
next = Irc.Client.receive(session.state, ":server 001 nick :Welcome")?
Irc.Client.send(next.state, "JOIN", ["#roc"])?
```

The caller opens the transport, writes `send` lines in order with CRLF, and feeds
complete received lines to `receive`. PING replies work during registration too.
Welcome numerics supply the accepted nickname, self NICK messages update it,
and ERROR closes the session. Call `disconnect` on transport EOF or failure.
Do not reuse a session after a failed write, which may have sent a partial line.

Session boundaries reject CR/LF/NUL injection, malformed commands, more than 15
parameters and oversized lines. The older `Irc.parse` stays permissive.
Nicknames and comparisons use RFC 1459 ASCII rules. Server-advertised nickname
limits and CASEMAPPING are not negotiated yet. CAP, SASL, reconnect policy and
socket buffering remain outside this initial client session.

### Server session

`Irc.Server` handles one downstream registration and dispatches validated
commands. It is not a standalone ircd, and does not own users or channels.

Start with `Irc.Server.start("bouncer.local")`, then call `receive(state, line)`.
Each result contains the next `state`, local `send` lines, `forward` lines for
the application, and `auth`: either `NoAuth` or `Verify(password)`.
Verify credentials outside the session and call `authorise(state, accepted)`.
Never log the `Verify` payload. No password is retained in session state.
The host must use a secure transport and an appropriate credential verifier.

Welcome requires successful authentication, NICK, USER and completion of any
CAP negotiation. This initial session advertises no capabilities and NAKs requests.
PING stays local. QUIT closes only this session, without forwarding upstream.
Client prefixes are rejected and tags are stripped from forwarded commands.
Nick uniqueness, routing, channel permissions, registration deadlines and rate
limits belong to the embedding application, not this single-session helper.

Run the Roc-only client/server test over ephemeral loopback TCP sockets:

```sh
roc protocols/irc/tests/sessions.roc
```

### Modes

```roc
Irc.Modes.parse("+o-v+b", ["nick", "other", "*!*@*"])
# [
#   { sign: Add, mode: 'o', arg: Arg("nick") },
#   { sign: Remove, mode: 'v', arg: Arg("other") },
#   { sign: Add, mode: 'b', arg: Arg("*!*@*") },
# ]

Irc.Modes.format(changes)
# { modes: "+o-v+b", args: ["nick", "other", "*!*@*"] }
```

Modes that take an arg (`o h v b e I q a k`, and `l` when added) consume the next one, and a missing arg becomes `NoArg`.

### Chat history

Answers IRCv3 `CHATHISTORY` requests from stored messages, oldest first.

```roc
Irc.History.select(entries, "BEFORE", ["msgid=d"], 2)
# Ok({ entries: [b, c], complete: False })

Irc.History.select(entries, "BETWEEN", ["timestamp=2026-09-08T12:00:00.000Z", "msgid=e"], 50)
```

Each entry is `{ time, msg }`, with `time` in the server-time format (`2026-09-08T12:00:00.000Z`).
`LATEST`, `BEFORE`, `AFTER`, `AROUND` and `BETWEEN` work like in go-libs, and an unknown `msgid` selects nothing.

### SASL

The PLAIN and EXTERNAL payloads, and the base64 `AUTHENTICATE` chunks both ways (IRCv3 SASL).

```roc
Irc.Sasl.params(Irc.Sasl.plain("", "jilles", "sesame"))
# ["AGppbGxlcwBzZXNhbWU="], one AUTHENTICATE line each

match Irc.Sasl.read(buffer, param) {
    More(next) => # keep `next`, more chunks are coming
    Done(challenge) => # the whole server challenge, decoded
    Abort => # send AUTHENTICATE *
}
```

Payloads are split into 400-character chunks, with a final `+` when the last one is exactly 400.
It uses `Base64` from the `data` package, so `irc` depends on `../../data`.

### CTCP and DCC

```roc
Irc.Ctcp.encode("ACTION", "waves")       # "\u(0001)ACTION waves\u(0001)"
Irc.Ctcp.decode(trailing)                # Ok({ command: "DCC", args: "SEND ..." })

Irc.Dcc.parse_send("file.txt 3232235777 1234 102400")
# Ok({ filename: "file.txt", host: "192.168.1.1", port: 1234, size: 102400, mode: Active })
```

`Irc.Dcc.parse_send` takes the IPv4 address as a number or an address as text, quoted filenames with spaces, and port `0` or a 5th token as passive DCC (`Passive(token)`).
`Irc.Dcc.format_send`, `format_resume` and `format_accept` write the args back.

### XDCC

```roc
Irc.Xdcc.parse_pack(" #3  12x  [45.6M]  some.movie.2024.mkv")
# Ok({ number: 3, gets: 12, size: Known(47815065), filename: "some.movie.2024.mkv" })

Irc.Xdcc.request(3)          # "XDCC SEND #3", to send to the bot
Irc.Xdcc.format_size(47815065) # "45.6M"
```

Pack lines follow iroffer's format. Sizes with an unreadable `[...]` come back as `Unknown`.
