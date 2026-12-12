# roc-libs

Roc libraries.

## Packages

Each directory with a `main.roc` package header is its own Roc package.

| Directory | Modules | Scope |
| --- | --- | --- |
| [`api-docs`](api-docs) | `ApiDocs` | API documentation pages: Scalar and Swagger UI |
| [`data`](data) | `Data`, `Pretty`, `JsonCodec`, `TomlCodec`, `XmlCodec`, `YamlCodec`, `JsonPrettifier`, `JsonValidator`, `Base64` | Data traversal, transformation, tree/table rendering, JSON/TOML/XML/YAML codecs, Base64 |
| [`tui`](tui) | `Tui` | Pure keys/mouse input, line editing, styled screens, gradients and tables |
| [`protocols/ftp`](protocols/ftp) | `Ftp` | FTP replies, commands and data connection addresses |
| [`protocols/irc`](protocols/irc) | `Irc` | IRC messages, client/server sessions and a single-network bouncer core |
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

Benchmarks live in [`bench`](bench), with results.

## Licence

MIT.
