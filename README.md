# roc-libs

Roc libraries.

## Packages

Each directory with a `main.roc` package header is its own Roc package.

| Directory | Modules | Scope |
| --- | --- | --- |
| [`api-docs`](api-docs) | `ApiDocs` | API documentation pages: Scalar and Swagger UI |
| [`data`](data) | `Data`, `DataPath`, `DataQuery`, `Pretty`, `SchemaExample`, `JsonC`, `JsonCodec`, `TomlCodec`, `XmlCodec`, `YamlCodec`, `JsonHighlight`, `TomlHighlight`, `XmlHighlight`, `YamlHighlight`, `SyntaxHighlight`, `TerminalColor`, `JsonPrettifier`, `JsonValidator`, `Base64` | Traversal, RFC 6901 lookup/replacement, compiled selectors, tree/table/CSV/gron/record rendering, request examples, data codecs and syntax highlighting, colour policy, Base64 |
| [`tui`](tui) | `Tui` | Pure keys/mouse input, line editing, styled screens, gradients and tables |
| [`protocols/ftp`](protocols/ftp) | `Ftp` | FTP replies, commands and data connection addresses |
| [`protocols/http`](protocols/http) | `Http` | Pure form encoding, Link fields and retry policy |
| [`protocols/irc`](protocols/irc) | `Irc` | IRC messages, client/server sessions and a single-network bouncer core |
| [`protocols/mail`](protocols/mail) | `Mail` | SMTP/POP3 commands and replies, bounded dot framing, message headers and UTF-8 MIME text |
| [`protocols/sftp`](protocols/sftp) | `Sftp` | SFTP v3 framing, attributes and typed file/directory requests and replies |
| [`protocols/torrent`](protocols/torrent) | `Torrent` | BitTorrent bencode, metainfo, trackers and peer wire |

The repository is private, so Roc can't download its release bundles by URL.
Use a path dependency for now:

```roc
app [main!] {
	pf: platform "...",
	data: "../roc-libs/data/main.roc",
}

import data.JsonPrettifier
```

## Development

Needs Roc 0.1.0.

```sh
cd data
roc fmt --check .
roc check main.roc
roc test main.roc
```

Each `.roc` file stays at 100 lines max, tests included. CI checks it.

For new and modified code, keep routines short and mostly linear, with named steps.
Use flat pattern matches for protocol decisions and focused helpers for parsing.
Don't write nested validation ladders, inline `if ... Ok ... else Err` checks,
or branches packed into long one-liners. Keep validation and error handling explicit.
Split long method chains across lines, with one operation per line, rather than
adding helpers just to shorten them.

Benchmarks live in [`bench`](bench), with results.

## Licence

MIT.
