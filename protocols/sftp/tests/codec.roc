app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	sftp: "../main.roc",
}

import pf.OsStr
import pf.Stdin
import pf.Stdout
import sftp.Sftp

main! : List(OsStr) => Try({}, _)
main! = |_args| {
	decoded = Sftp.decode(Stdin.read_to_end!()?)?
	_ = (if (decoded.rest.is_empty()) Ok({}) else Err(TrailingBytes))?
	checked = match decoded.packet.kind {
		1 => {
			info = Sftp.read_version(decoded.packet)?
			_ = (if (info.version == 3) Ok({}) else Err(UnsupportedVersion))?
			Sftp.init(info.extensions)?
		}
		2 => {
			info = Sftp.read_version(decoded.packet)?
			Sftp.version(info.version, info.extensions)?
		}
		101 => Sftp.status(Sftp.read_status(decoded.packet)?)?
		105 => {
			info = Sftp.Attributes.read_packet(decoded.packet)?
			Sftp.Attributes.packet(info.id, info.attrs)?
		}
		_ if (decoded.packet.kind >= 3 and decoded.packet.kind <= 19) or decoded.packet.kind == 200 => Sftp.Request.encode(Sftp.Request.decode(decoded.packet)?)?
		_ => decoded.packet
	}
	Stdout.line!(Encoding.Json.to_str(Sftp.encode(checked)?))
}
