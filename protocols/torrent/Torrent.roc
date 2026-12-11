## BitTorrent v1 (BEP 3): bencode, and the metainfo of .torrent files.
import Bencoded
import Decode
import Encode
import TorrentFile
import MetaTypes
import Sha1

Torrent :: [].{

	## A bencoded value: `Integer`, `ByteString`, `List` or `Dictionary`.
	## Byte strings and dictionary keys stay `List(U8)`.
	Value : Bencoded

	## Where decoding failed, as a byte offset into the input.
	DecodeErr : Bencoded.DecodeErr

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
}

expect Torrent.decode(Str.to_utf8("d4:infod6:lengthi3e4:name1:aee")).map_ok(Torrent.encode) == Ok(Str.to_utf8("d4:infod6:lengthi3e4:name1:aee"))
