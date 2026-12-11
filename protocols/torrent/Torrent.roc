## BitTorrent v1 (BEP 3): bencode, .torrent metainfo, trackers and the peer wire.
import Announce
import Bitfield
import Handshake
import Piece
import Wire
import Value
import Decode
import Encode
import TorrentFile
import MetaTypes
import Sha1
import TrackerReply

Torrent :: [].{

	## A bencoded value: `Integer`, `ByteString`, `List` or `Dictionary`.
	## Byte strings and dictionary keys stay `List(U8)`.
	Value : Value

	## Where decoding failed, as a byte offset into the input.
	DecodeErr : Value.DecodeErr

	FileEntry : MetaTypes.FileEntry
	Info : MetaTypes.Info
	MetaInfo : MetaTypes.MetaInfo
	MetaInfoErr : MetaTypes.MetaInfoErr

	## Decode one whole value, strictly: no leading zeros, `-0` or `+`,
	## sorted keys, nothing after the value, 64 nesting levels max.
	decode : List(U8) -> Try(Value, DecodeErr)
	decode = Decode.decode

	## Encode a value, with dictionary keys sorted.
	encode : Value -> List(U8)
	encode = Encode.encode

	## Decode and validate a .torrent file, up to 64 MiB.
	read_metainfo : List(U8) -> Try(MetaInfo, MetaInfoErr)
	read_metainfo = TorrentFile.read

	## Every tracker url, `announce` first, trimmed and without duplicates.
	trackers : MetaInfo -> List(Str)
	trackers = TorrentFile.trackers

	## The size of all the files together.
	total_length : Info -> I64
	total_length = TorrentFile.total_length

	## The info hash as 40 lowercase hex characters, as magnet links use it.
	info_hash_hex : MetaInfo -> Str
	info_hash_hex = |meta| Sha1.to_hex(meta.info_hash)

	## Which pieces a peer has: `.contains(i)`, `.set(i)`, `.count()`, `.bytes`.
	## `bitfield(n)` has all n pieces missing, `read_bitfield` checks a peer's.
	Bitfield : Bitfield
	bitfield : U64 -> Bitfield
	bitfield = Bitfield.empty
	read_bitfield : List(U8), U64 -> Try(Bitfield, [WrongLength({ got : U64, want : U64 }), SpareBitsSet])
	read_bitfield = Bitfield.from_bytes

	## The 68-byte handshake for a 20-byte info hash and peer id.
	handshake : List(U8), List(U8) -> List(U8)
	handshake = Handshake.encode

	## The remote peer id, when the bytes are a handshake for `info_hash`.
	read_handshake : List(U8), List(U8) -> Try(List(U8), Handshake.Err)
	read_handshake = Handshake.decode

	## `KeepAlive`, `Choke`, `Have(index)`, `Request({ index, begin, length })`,
	## `Piece({ index, begin, data })`... and `Unknown({ id, payload })`.
	PeerMessage : Wire.Message

	encode_message : PeerMessage -> List(U8)
	encode_message = Wire.encode

	## The 1st message in a buffer and the bytes after it, or `Incomplete`.
	decode_message : List(U8) -> Try({ message : PeerMessage, rest : List(U8) }, Wire.DecodeErr)
	decode_message = Wire.decode

	## `info_hash`, `peer_id`, `port` and `left`, then optional counts, `event`, `numwant`.
	AnnounceRequest : Announce.Request
	announce_url : Str, AnnounceRequest -> Str
	announce_url = Announce.url

	## `interval`, `peers` as `{ host, port }`... or `Err(Failure(reason))`.
	AnnounceReply : TrackerReply.Reply
	read_announce : List(U8) -> Try(AnnounceReply, TrackerReply.Err)
	read_announce = TrackerReply.read

	## A piece being downloaded: `.next_request()`, `.store(begin, data)`, `.verify()`.
	Piece : Piece
	piece : U32, List(U8), U64 -> Piece
	piece = Piece.new
}

expect Torrent.decode(Str.to_utf8("d4:infod6:lengthi3e4:name1:aee")).map_ok(Torrent.encode) == Ok(Str.to_utf8("d4:infod6:lengthi3e4:name1:aee"))
