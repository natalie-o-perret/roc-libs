# torrent

BitTorrent building blocks for Roc.

## Torrent

Decodes and encodes bencode (BEP 3), the format of .torrent files and tracker responses.

```roc
import torrent.Torrent

Torrent.decode(Str.to_utf8("d3:bar4:spam3:fooi42ee"))
# Ok(Dictionary({ "bar": ByteString("spam"), "foo": Integer(42) }))

Torrent.encode(List([Integer(1), ByteString(Str.to_utf8("a"))]))
# "li1e1:ae" as bytes
```

Byte strings and dictionary keys stay `List(U8)`, since torrents carry binary data like piece hashes.
Decoding is strict, like the spec: no leading zeros, no `-0` or `+`, dictionary keys strictly sorted, nothing after the value, 64 nesting levels max.
Errors carry the byte offset where decoding failed.
Encoding always writes dictionary keys sorted.

### Metainfo

Reads a .torrent file into a `MetaInfo` record and validates it the way go-libs' `metainfo` does.

```roc
meta = Torrent.read_metainfo(bytes)?

meta.info.name                  # "debian-13.8.0-amd64-netinst.iso"
meta.info.files                 # Single(794820608), or Multi([{ path, length }, ...])
Torrent.total_length(meta.info) # 794820608
Torrent.info_hash_hex(meta)     # "e75a1a6b922815d64cfa9b8904208d3a85143495"
Torrent.trackers(meta)          # announce first, then announce-list, trimmed and deduplicated
```

Errors say what's wrong, like `Missing("pieces")` or `PieceCount({ got: 1, want: 2 })`.
The info hash is a SHA-1, done in pure Roc since the builtin `Crypto` has no SHA-1. It's only there for BitTorrent ids, not for anything security-related.

### Bitfield

Which pieces a peer has, as in the `bitfield` message: bit `i`, high bit first.

```roc
field = Torrent.bitfield(10).set(3).set(9)
field.contains(3)  # True
field.count()      # 2
field.bytes        # [0x10, 0x40], ready for the wire

Torrent.read_bitfield(payload, piece_count) # Err(WrongLength(...)) or Err(SpareBitsSet) when it doesn't fit
```

`set` returns a new bitfield, and an out-of-range index leaves it unchanged.

### Peer wire

The handshake and messages that peers exchange, as bytes in and out. The connection itself is up to your platform, like basic-cli's `Tcp`.

```roc
send!(Torrent.handshake(meta.info_hash, my_peer_id))
remote_id = Torrent.read_handshake(received, meta.info_hash)?

send!(Torrent.encode_message(Request({ index: 0, begin: 0, length: 16384 })))

match Torrent.decode_message(buffer) {
    Ok({ message: Piece({ index, begin, data }), rest }) => ...
    Ok({ message, rest }) => ...
    Err(Incomplete) => # read more bytes, then try again
    Err(TooLarge(_)) | Err(BadPayload(_)) => # drop the peer
}
```

Messages are typed: `KeepAlive`, `Choke`, `Unchoke`, `Interested`, `NotInterested`, `Have`, `Bitfield`, `Request`, `Piece`, `Cancel`, and `Unknown({ id, payload })` for extensions.
Payload sizes are checked on decode, and messages over 4 MiB are refused, like go-libs.

### Trackers

Builds the announce url of an HTTP tracker and reads its reply. The HTTP request itself is up to your platform.

```roc
url = Torrent.announce_url(tracker, { info_hash: meta.info_hash, peer_id, port: 6881, left: size, event: Started })
response = Http.send!(Request.from_method(GET).with_uri(url), {})?

# trackers answer 503 with an HTML page when they're busy, so check the status 1st
reply = Torrent.read_announce(Response.body(response))?
reply.interval # seconds until the next announce
reply.peers    # [{ host: "10.0.0.1", port: 6881 }, ...]
```

Compact (BEP 23) and dict peer lists both work, and a `failure reason` comes back as `Err(Failure(reason))`.
Checked against Ubuntu's real tracker, then a handshake with one of its peers.

### Pieces

Tracks one piece while it downloads: which 16 KiB blocks to request, what came in, and the SHA-1 check at the end.

```roc
piece = Torrent.piece(index, hash, length)  # hash from meta.info.pieces

{ piece: requested, block } = piece.next_request()?   # block goes in Request(block)
stored = requested.store(begin, data)?                # from a Piece({ index, begin, data }) message
stored.reset_requests()                               # when the peer chokes: requested blocks are missing again
stored.verify()                                       # Ok(bytes), Err(Incomplete) or Err(HashMismatch)
```

All of `Torrent` together downloads real pieces: from Ubuntu 26.04.1's `.torrent`, announcing to its tracker, the handshake with a peer, then `Interested`, `Request` and `Piece` messages, piece 0 came in as 16 blocks and its SHA-1 matched.
