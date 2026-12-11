# Benchmarks

One app per package. Each operation runs 5 times, each run timed on its own, and the median is printed with the throughput.
Inputs are built in memory from a runtime value, so the compiler can't work them out ahead of time.

```sh
roc build bench/data.roc --opt=speed && ./data
roc build bench/torrent.roc --opt=speed && ./torrent
roc build bench/irc.roc --opt=speed && ./irc
```

CI runs them on every pull request, so the numbers are in the job logs.

## Results

Roc 0.1.0, `--opt=speed`, Intel Core Ultra 7 268V, median of 5 runs.

| Benchmark | Input | Median | Throughput |
| --- | --- | --- | --- |
| `JsonPrettifier.reindent` | 13.3 MB of JSON | 81 ms | 164 MB/s |
| `JsonValidator.check` | 13.3 MB of JSON | 22 ms | 602 MB/s |
| `Base64.encode` | 8 MB | 9.6 ms | 831 MB/s |
| `Base64.decode` | 8 MB | 17 ms | 471 MB/s |
| `Torrent.decode` | 8.8 MB of bencode | 106 ms | 82 MB/s |
| `Torrent.encode` | 8.8 MB of bencode | 60 ms | 146 MB/s |
| `Piece` store + `verify` | 4 MiB piece, SHA-1 | 19 ms | 224 MB/s |
| `Torrent.decode_message` | 1000 `Piece` messages of 16 KiB | 17 µs | |
| `Irc.parse` | 100k tagged PRIVMSG lines | 59 ms | 190 MB/s |
| `Irc.format` | 100k messages | 55 ms | 205 MB/s |

`decode_message` doesn't copy the block data: the payload is a slice of the buffer, so it costs about 17 ns per message whatever the block size.
