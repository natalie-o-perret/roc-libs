## Read a .torrent file: its `info` dict, trackers and info hash.
import Value
import Decode
import Encode
import Fields
import Fixtures
import InfoDict
import MetaTypes
import Sha1

TorrentFile :: [].{
	read : List(U8) -> Try(MetaTypes.MetaInfo, MetaTypes.MetaInfoErr)
	read = |bytes| {
		top_value = (if (bytes.len() > max_size) Err(TooLarge) else Decode.decode(bytes).map_err(|err| Bencode(err)))?
		top = Fields.as_dict(top_value, "torrent")?
		info_value = Fields.required(top, "info")?
		info = InfoDict.parse(Fields.as_dict(info_value, "info")?)?
		Ok({
			announce: Fields.optional_str(top, "announce"),
			announce_list: Fields.str_lists(top, "announce-list"),
			comment: Fields.optional_str(top, "comment"),
			created_by: Fields.optional_str(top, "created by"),
			creation_date: Fields.optional_int(top, "creation date"),
			info,
			info_hash: Sha1.hash(Encode.encode(info_value)),
		})
	}

	trackers : MetaTypes.MetaInfo -> List(Str)
	trackers = |meta|
		[meta.announce]
			.concat(meta.announce_list.join())
			.map(|url| url.trim())
			.keep_if(|url| url != "")
			.fold([], |unique, url| if (unique.contains(url)) unique else unique.append(url))

	total_length : MetaTypes.Info -> I64
	total_length = |info| match info.files {
		Single(length) => length
		Multi(entries) => entries.map(|entry| entry.length).sum()
	}
}

max_size : U64
max_size = 64 * 1024 * 1024

text = Fixtures.text

dict_of = Fixtures.dict_of

single = dict_of([("name", text("test.iso")), ("piece length", Integer(524288)), ("pieces", Fixtures.zero_hashes(2)), ("length", Integer(1048576))])

read_top = |pairs| TorrentFile.read(Encode.encode(dict_of(pairs)))

expect {
	result = read_top([("announce", text("http://t.example/announce")), ("info", single)])
	result.map_ok(|meta| (meta.info.name, meta.info.files, meta.info.pieces.len(), TorrentFile.total_length(meta.info), meta.announce))
		== Ok(("test.iso", Single(1048576), 2, 1048576, "http://t.example/announce"))
}
expect read_top([("info", single)]).map_ok(|meta| Sha1.to_hex(meta.info_hash)) == Ok("75123cbc1a8bbcb211ccc98245ccb0101f973864")
expect {
	files = List([
		dict_of([("length", Integer(131072)), ("path", List([text("a.flac")]))]),
		dict_of([("length", Integer(131072)), ("path", List([text("cd2"), text("b.flac")]))]),
	])
	album = dict_of([("name", text("album")), ("piece length", Integer(262144)), ("pieces", Fixtures.zero_hashes(1)), ("files", files)])
	read_top([("info", album)]).map_ok(|meta| (meta.info.files, TorrentFile.total_length(meta.info)))
		== Ok((Multi([{ path: ["a.flac"], length: 131072 }, { path: ["cd2", "b.flac"], length: 131072 }]), 262144))
}
expect {
	tiers = List([List([text("http://a/announce"), text("http://b/announce")]), List([text(" http://c/announce "), text("  ")])])
	read_top([("announce", text("http://a/announce")), ("announce-list", tiers), ("info", single)]).map_ok(TorrentFile.trackers)
		== Ok(["http://a/announce", "http://b/announce", "http://c/announce"])
}
expect read_top([("announce", text("x"))]) == Err(Missing("info"))
expect TorrentFile.read(Str.to_utf8("li1ee")) == Err(WrongType("torrent"))
expect TorrentFile.read(Str.to_utf8("d4:info")) == Err(Bencode(UnexpectedEnd))
