# roc-libs

Roc libraries.

## Packages

Each directory with a `main.roc` package header is its own Roc package.

| Directory | Modules | Scope |
| --- | --- | --- |
| [`data`](data) | `JsonFormatter` | Structured-data formatting |
| [`protocols/irc`](protocols/irc) | `Message` | IRC building blocks |
| [`protocols/torrent`](protocols/torrent) | `Bencode` | BitTorrent building blocks |

The repository is private, so Roc can't download its release bundles by URL.
Use a path dependency for now:

```roc
app [main!] {
	pf: platform "...",
	data: "../roc-libs/data/main.roc",
}

import data.JsonFormatter
```

## Development

Needs Roc 0.1.0.

```sh
cd data
roc fmt --check .
roc check main.roc
roc test main.roc
```

## Licence

MIT.
