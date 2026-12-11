## SFTP v3 wire building blocks. The authenticated transport stays external.
import Wire
import Version
import Status
import Pairs
import Attributes
import Request
import Response

Sftp :: [].{
	Packet : Wire.Packet
	Extension : Pairs.Pair
	VersionInfo : Version.Info
	StatusInfo : Status.Info
	Attributes : Attributes
	Request : Request
	Response : Response

	## One packet and the unconsumed bytes, or `Incomplete` to read more.
	decode : List(U8) -> Try({ packet : Packet, rest : List(U8) }, [Incomplete, InvalidLength(U32)])
	decode = Wire.decode

	## At most 16 MiB for the type and payload together.
	encode : Packet -> Try(List(U8), [TooLarge])
	encode = Wire.encode

	init : List(Extension) -> Try(Packet, [TooLarge])
	init = |extensions| Version.packet(1, 3, extensions)

	version : U32, List(Extension) -> Try(Packet, [TooLarge])
	version = |negotiated, extensions| Version.packet(2, negotiated, extensions)

	## Returns the advertised number. Only speak v3 after negotiation selects 3.
	read_version : Packet -> Try(VersionInfo, [WrongType(U8), Incomplete])
	read_version = Version.read

	status : StatusInfo -> Try(Packet, [TooLarge])
	status = Status.packet

	read_status : Packet -> Try(StatusInfo, [WrongType(U8), Incomplete, InvalidUtf8, TrailingBytes])
	read_status = Status.read
}

expect Sftp.init([]).map_ok(Sftp.read_version) == Ok(Ok({ version: 3, extensions: [] }))
expect Sftp.version(3, [([0xFF], [0])]).map_ok(Sftp.read_version) == Ok(Ok({ version: 3, extensions: [([0xFF], [0])] }))
expect Sftp.status({ id: 3, code: 99, message: "é", language: "en" }).map_ok(Sftp.read_status) == Ok(Ok({ id: 3, code: 99, message: "é", language: "en" }))
