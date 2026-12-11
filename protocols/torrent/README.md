# torrent

BitTorrent building blocks for Roc.

## Bencode

Decodes and encodes bencode (BEP 3), the format of .torrent files and tracker responses.

```roc
import torrent.Bencode

Bencode.decode(Str.to_utf8("d3:bar4:spam3:fooi42ee"))
# Ok(Dictionary({ "bar": ByteString("spam"), "foo": Integer(42) }))

Bencode.encode(List([Integer(1), ByteString(Str.to_utf8("a"))]))
# "li1e1:ae" as bytes
```

Byte strings and dictionary keys stay `List(U8)`, since torrents carry binary data like piece hashes.
Decoding is strict, like the spec: no leading zeros, no `-0` or `+`, dictionary keys strictly sorted, nothing after the value, 64 nesting levels max.
Errors carry the byte offset where decoding failed.
Encoding always writes dictionary keys sorted.
