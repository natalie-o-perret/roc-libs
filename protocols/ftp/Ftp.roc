## FTP building blocks (RFC 959, RFC 2428): replies, commands, and the
## data connection addresses. The connections stay with the platform.
import Command
import Passive
import Reply

Ftp :: [].{

	## `{ code, lines }`, read from a stream with `Ftp.Reply.read(buffer)`,
	## then `reply.kind()` or `reply.format()`.
	Reply : Reply

	## `Ftp.Command.parse(line)` and `Ftp.Command.format({ name, arg })`.
	Command : Command

	## `Ftp.Passive.parse_pasv(reply)`, `parse_epsv`, `format_port`, `format_eprt`.
	Passive : Passive
}

expect Ftp.Reply.read(Str.to_utf8("227 Entering Passive Mode (10,0,0,1,156,64)\r\n")).map_ok(|read| Ftp.Passive.parse_pasv(read.reply)) == Ok(Ok({ host: "10.0.0.1", port: 40000 }))
expect Ftp.Command.format({ name: "PASV", arg: "" }) == "PASV\r\n"
