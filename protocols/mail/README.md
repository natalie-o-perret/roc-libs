# Mail helpers

Pure Roc building blocks for SMTP (RFC 5321), POP3 (RFC 1939/2449) and a small
RFC 5322/MIME text profile. Exported through `Mail.Smtp`, `Mail.Pop3` and
`Mail.Message`. No sockets, TLS, credentials lookup, clocks or disk effects.
The only package dependency is this repository's `data.Base64`.

## SMTP

```roc
import mail.Mail

Mail.Smtp.command(Ehlo("client.example.com"))
Mail.Smtp.command(MailFrom("sender@example.com"))
Mail.Smtp.command(RcptTo("recipient@example.com"))
Mail.Smtp.command(Data)
Mail.Smtp.read("250-hello\r\n250 SIZE 1000000\r\n".to_utf8())
```

Commands also include HELO, RSET, NOOP, STARTTLS and QUIT. Address commands
preserve case and accept unquoted ASCII dot-atoms with DNS-style domains.
MAIL FROM accepts the empty reverse path. Quoted local parts, address literals,
unqualified Postmaster, SMTPUTF8 and ESMTP command parameters are not supported.

`read` returns `{ reply: { code, lines }, rest }`. Replies must have matching
codes on every multiline continuation. Lines are capped at 512 bytes including
CRLF, and replies at 128 lines. `classify` separates 2xx/3xx/4xx/5xx replies.

`data(message, max_bytes)` checks the unstuffed size and 7-bit content, applies
dot-stuffing, then appends the terminating dot line. Non-empty input must end in
CRLF. Bare CR/LF, NUL, high-bit bytes and lines over 1000 bytes are rejected.
`read_data(buffer, max_bytes)` reverses this, preserving following replies.
The extra transparency dot does not count towards the 1000-byte text line limit.

The caller owns sequencing. Wait for 354 before writing DATA and for the final
250 before reporting acceptance. A lost final reply means delivery is uncertain,
not that retrying is safe. STARTTLS only formats a command, it does not secure
a connection. Validate certificates, finish TLS and repeat EHLO after upgrading.

## POP3

`command` formats USER, PASS, STAT, LIST, UIDL, RETR, DELE, TOP, RSET, NOOP,
CAPA, STLS and QUIT. Use `ListAll`/`UidlAll` for no-argument forms. Message
numbers start at 1. Commands are capped at 255 bytes and status lines at 512.

`read` returns `{ reply: { ok, text }, rest }`. `read_multi(buffer, max_bytes)`
also reads the dot-terminated body for RETR, TOP, CAPA and no-argument LIST/UIDL.
A negative status returns immediately without consuming another response.
Bodies preserve raw octets, including non-UTF-8 data, with a 1000-byte decoded
line cap. This generic reader does not interpret LIST/UIDL or validate CAPA's
stricter per-line grammar.

Only use USER/PASS on an already authenticated TLS connection. Encoded PASS
commands contain the password, do not log them. STLS does not perform TLS.
DELE marks messages for deletion, QUIT can commit it, and RSET clears marks.
The library never sends these commands or changes a mailbox automatically.

## Messages

`Message.read(bytes)` splits a complete message into ordered, repeated headers
and raw body bytes. It unfolds continuation lines and keeps header name case.
`Message.write({ headers, body })` validates ASCII headers and preserves the
body unchanged. Headers are capped at 64 KiB with 998-byte physical lines.
Writing does not fold long values. Header names/values cannot inject CR/LF.

`Message.text(headers, body)` produces UTF-8 `text/plain` with Base64 wrapping
at 76 characters. It supplies MIME-Version, Content-Type and transfer encoding,
rejecting conflicting caller headers. The resulting body works over 7-bit SMTP.
The caller supplies From, Date, Message-ID and recipients, and must remove Bcc
before transmission. Header fields are not an envelope or full address validator.

`Message.decode_text(message)` accepts plain text with UTF-8/US-ASCII charset
and Base64, 7bit or 8bit transfer encoding. Unsupported media types, charsets
and transfer encodings fail explicitly. Attachments, multipart, quoted-printable,
encoded-word headers, HTML, IMAP and SASL/OAuth are not implemented yet.

## Parsing and checks

SMTP/POP3 readers require CRLF, return unconsumed bytes, and report `Incomplete`
without a partial result. Retain the original buffer and append input before
retrying. These are buffered decoders, not streaming message storage. Choose
a realistic message-size cap and enforce transport timeouts outside the library.
Message.read itself expects a complete message and only bounds its headers.

```sh
roc fmt --check .
roc check main.roc
roc test main.roc
```
