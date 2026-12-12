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

### Bouncer core

`Irc.Bouncer` combines both sessions for one account, one upstream network and
at most one downstream connection. It is a pure core, not a standalone daemon.

```roc
started = Irc.Bouncer.start({ nick: "nick", user: "user", real_name: "Name" }, "bouncer.local", 100)?
# Write started.upstream to the upstream connection, adding CRLF.
welcomed = Irc.Bouncer.upstream(started.state, ":server 001 nick :Welcome")?
attached = Irc.Bouncer.attach(welcomed.state)?
# Feed client lines to Bouncer.downstream. Verify its auth request externally,
# then call Bouncer.authorise(state, accepted).
```

Outputs contain the next `state`, `upstream` and `downstream` lines without CRLF,
an `auth` request, and `close` for the downstream transport. Apply outputs in
order. On a write failure, drop that connection rather than retrying a possibly
partial line. Call `detach` for downstream EOF, `disconnect` for upstream EOF.
Keep servicing the upstream even while detached, including PING/PONG.

Only successful downstream registration receives live traffic or replay.
The upstream nickname is authoritative. QUIT detaches the client without
quitting upstream. Incoming PRIVMSG/NOTICE history has one global message-count
bound, including private messages. Zero disables history. Reattachment replays
recent messages, so messages already seen can repeat. Outgoing messages are only
recorded if the upstream echoes them. There is no durable storage or delivery cursor.

Confirmed self JOIN/PART/KICK events track joined channels using RFC 1459 case
mapping. Reattachment restores self JOINs and requests fresh NAMES and TOPIC
from upstream rather than maintaining a potentially stale member/mode cache.
No capabilities are advertised downstream, and tags are stripped in both directions.

The same Roc loopback harness exercises two sequential authenticated attachments,
offline history eviction, NAMES/TOPIC refresh, relay, local QUIT, persistent
upstream keepalive and rejected credentials. CI runs it without external peers.

The embedding application still owns TCP/TLS, credential verification, connection
deadlines, rate limits and reconnect policy. The pinned basic-cli platform has
TCP connect/listen but no raw TLS transport. This is not yet a production bouncer,
full ircd, multi-user/multi-network service or IRCv3 CAP/SASL implementation.

### Local room

`Irc.Room` supplies the pure routing used by the local server application.
It has one public channel, `#roc`, at most 12 registered users, and RFC 1459
nicknames capped at 24 bytes. Authenticate with `Irc.Server` before calling
`Room.add(state, connection_id, nick)`, then feed its `forward` lines to
`Room.receive`. Results contain the next state and `{ id, line }` deliveries.
Call `Room.remove` on disconnect to notify the other members.

JOIN/PART, channel PRIVMSG/NOTICE, NAMES, a fixed TOPIC and unique NICK changes
are supported. There are no private messages, channel modes, operators or
server links. The bounds keep a whole NAMES reply within one IRC line.

### Server-owned sessions

`Irc.ServerSessions` keeps authenticated logical identities separate from socket
IDs. Call `attach(state, connection_id, Account(account_id), requested_nick)`
only after external authentication. It returns the accepted nickname and replay
lines, with the original nickname and channel membership on reattachment.
Only one connection can attach to an account at a time.

`receive` routes validated room commands and returns deliveries addressed to
connection IDs, never internal member IDs. `detach` preserves account state
without broadcasting QUIT. `logout` releases the nickname, channel membership
and that account's history. `Transient` owners retain the old disconnect cleanup.

Recent incoming PRIVMSG/NOTICE history is bounded to 100 messages per account.
Replay restores JOIN/NAMES/TOPIC from the authoritative room state, followed by
recent messages. Already seen messages can repeat, and older messages are evicted.
No credentials, sockets, clock, durable storage or upstream connection live in
this pure core. Dormant sessions still count towards the room's 12-member bound.

### basic-cli applications

The executable shells in `apps/` use the same pinned basic-cli platform as the
harness. All connections and listeners are hardcoded to `127.0.0.1`. These are
plaintext local development tools, not Internet-facing IRC services.

Set `IRC_PASSWORD` to a private random token of 16-128 UTF-8 bytes in each
terminal. It is a shared local token, not a stored password hash. The public
fixture below is for a disposable local check only:

```sh
export IRC_PASSWORD=local-test-token
roc protocols/irc/apps/server.roc -- 6667
# In another terminal, with the same environment:
roc protocols/irc/apps/client.roc -- 6667 alice 'JOIN #roc'
# In a third terminal:
roc protocols/irc/apps/client.roc -- 6667 bob 'JOIN #roc' 'PRIVMSG #roc :hello alice' QUIT
```

The server prints `LISTEN <port>`. Port zero selects a free loopback port.
It caps all accepted connections at 12, registration at 10 seconds, and idle
sessions at 60 seconds with a PING after 30 seconds. Failed peers are removed
without terminating the other sessions. Transport writes have a 2-second bound.

The client sends its command arguments after welcome, handles PING/PONG and
waits for EOF after QUIT. Without QUIT it receives until disconnect or Ctrl-C.
Output quotes and escapes received lines rather than executing terminal control
characters. This is a scriptable client, not an interactive chat UI.

For separate accounts, set `IRC_ACCOUNTS` on the server to newline-separated
`name=token` entries, and set `IRC_PASSWORD=name:token` on each client.
Names use lowercase ASCII letters, digits, `_` and `-`, at most 32 bytes.
Tokens must be distinct, 16-128 bytes, with `name:token` fitting 128 bytes.
At most 12 accounts and one connection per account are allowed.
Unknown accounts, wrong tokens and duplicate account logins get the same refusal.
An invalid `IRC_ACCOUNTS` fails startup, it never falls back to the shared token.
Without that variable the original shared `IRC_PASSWORD` mode is unchanged.
These are still plaintext local development credentials, not password hashes.

Account mode includes the bouncer behaviour inside the server, without a proxy
connection. QUIT, EOF, timeouts and write failures detach the socket but keep the
account's nickname, channel membership and 100-message recent incoming history.
Reconnect with the same account credentials to resume, even if the new client
requests a different nickname. Another account cannot claim a retained nickname.

The local `LOGOUT` command takes no arguments and ends only the authenticated
connection's logical session. It releases that nickname and deletes its recent
history. It is an application command, not an advertised IRCv3 capability.
Shared-token mode remains transient, so QUIT still removes its member normally.
Server restarts lose all session state. Recent replay can duplicate messages
already seen and does not guarantee delivery beyond its 100-message bound.

For example, set `IRC_ACCOUNTS` to `alice=alice-test-token` on the server and
`IRC_PASSWORD=alice:alice-test-token` on a client. Those public fixtures are for
local testing only. Start the server normally, then reconnect the client after
QUIT without running `apps/bouncer.roc`. Keep the standalone bouncer for other
servers that do not provide persistent sessions themselves.

The bouncer keeps one upstream session alive and accepts one downstream at a
time, with the same registration/idle bounds and a 100-message recent history.
It uses the same local token upstream and downstream. Start it beside the local
server, then connect a client to its listening port:

```sh
roc protocols/irc/apps/bouncer.roc -- 6668 6667 persistent
roc protocols/irc/apps/client.roc -- 6668 frontend 'JOIN #roc'
```

QUIT closes only the downstream connection. Reattachment authenticates again,
restores joined channels and replays recent incoming messages. Killing the
bouncer loses its in-memory state. Upstream failure exits the application,
there is no automatic reconnect or durable storage.

The executable test builds all three programs and launches them from Roc:

```sh
roc build protocols/irc/apps/server.roc --output=irc-server
roc build protocols/irc/apps/client.roc --output=irc-client
roc build protocols/irc/apps/bouncer.roc --output=irc-bouncer
roc protocols/irc/tests/apps.roc -- ./irc-server ./irc-client ./irc-bouncer
```

The focused server-owned persistence check needs only the server binary:

```sh
roc protocols/irc/tests/apps.roc -- ./irc-server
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
