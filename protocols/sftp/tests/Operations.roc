import pf.Cmd
import sftp.Sftp
import Fixtures
import Peer

Operations :: [].{
	run! : Cmd.Child => Try({}, _)
	run! = |child| {
		_ = Peer.send!(child, Sftp.init([])?)?
		packet = Peer.receive!(child, [])?
		version = Sftp.read_version(packet)?
		_ = Fixtures.check(version.version == 3, "OpenSSH negotiates v3")?
		_ = Fixtures.check(Sftp.version(version.version, version.extensions)? == packet, "lossless VERSION")?
		attrs = Sftp.Attributes.empty
		source = Str.to_utf8("source.bin")
		folder = Str.to_utf8("folder")
		target = Str.to_utf8("folder/renamed.bin")
		handle = Peer.handle!(child, 44, Open({ path: source, flags: 27, attrs }))?
		data = List.repeat(0, 512).map_with_index(|_, index| index.to_u8_wrap())
		_ = Peer.ok!(child, 45, Write({ handle, offset: 0, data }))?
		content = Peer.exchange!(child, 46, Read({ handle, offset: 0, length: 512 }))?
		_ = Fixtures.check(content == Data(data), "binary file contents")?
		_ = size!(child, handle, 47, 512)?
		_ = Peer.ok!(child, 48, Fsetstat({ handle, attrs: { ..attrs, size: Present(0) } }))?
		_ = size!(child, handle, 49, 0)?
		_ = Peer.ok!(child, 50, Close(handle))?
		_ = Peer.ok!(child, 53, Mkdir({ path: folder, attrs }))?
		_ = Peer.ok!(child, 51, Rename({ oldpath: source, newpath: target }))?
		directory = Peer.handle!(child, 55, Opendir(folder))?
		_ = Peer.listing!(child, directory, 60, False)?
		_ = Peer.ok!(child, 80, Close(directory))?
		_ = Peer.ok!(child, 52, Remove(target))?
		_ = Peer.ok!(child, 54, Rmdir(folder))?
		stat = Peer.exchange!(child, 43, Stat(['.']))?
		_ = Fixtures.check(
			match stat {
				Attrs(_) => True
				_ => False
			},
			"STAT attributes",
		)?
		unsupported = Peer.exchange!(child, 42, Extended({ name: Str.to_utf8("unsupported@roc-libs.test"), data: [] }))?
		Fixtures.check(
			match unsupported {
				Status({ code: 8, .. }) => True
				_ => False
			},
			"unsupported extension status",
		)
	}
}

size! : Cmd.Child, List(U8), U32, U64 => Try({}, _)
size! = |child, handle, id, expected| match Peer.exchange!(child, id, Fstat(handle))? {
	Attrs(attrs) => Fixtures.check(attrs.size == Present(expected), "FSTAT size, including explicit zero")
	other => Err(UnexpectedReply(Str.inspect(other)))
}
