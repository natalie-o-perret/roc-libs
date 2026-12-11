# ftp

FTP building blocks for Roc (RFC 959, RFC 2428). The control and data connections stay with your platform, like basic-cli's `Tcp`.

## Ftp

```roc
import ftp.Ftp

conn.write_bytes!(Str.to_utf8(Ftp.Command.format({ name: "PASV", arg: "" })))?

match Ftp.Reply.read(buffer) {
    Ok({ reply, rest }) => reply.kind() # Preliminary, Completion, Intermediate, TransientError or PermanentError
    Err(Incomplete) => # read more bytes, then try again
    Err(Malformed(line)) => # not FTP
}

Ftp.Passive.parse_pasv(reply) # Ok({ host: "194.108.117.16", port: 1033 })
Ftp.Passive.parse_epsv(reply) # Ok(6446)
Ftp.Passive.format_port("10.0.0.1", 40000) # Ok("10,0,0,1,156,64")
Ftp.Passive.format_eprt("::1", 40000)      # "|2|::1|40000|"
```

Multi-line replies accept intermediate lines without the code, like the ` UTF8` lines of `FEAT`, as RFC 959 allows.
`PASV` replies without parentheses work too.
Checked against `test.rebex.net`: banner, login, `FEAT`, `PASV`, then a `LIST` over the data connection.
