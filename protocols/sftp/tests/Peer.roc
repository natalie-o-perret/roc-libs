import pf.Cmd
import pf.Duration
import sftp.Sftp
import Fixtures

Peer :: [].{
	send! : Cmd.Child, Sftp.Packet => Try({}, _)
	send! = |child, packet| child.write_bytes!(Sftp.encode(packet)?, Duration.seconds(10))

	receive! : Cmd.Child, List(U8) => Try(Sftp.Packet, _)
	receive! = |child, buffer| match Sftp.decode(buffer) {
		Ok(decoded) => {
			_ = Fixtures.check(decoded.rest.is_empty(), "one reply per request")?
			Ok(decoded.packet)
		}
		Err(Incomplete) => {
			chunk = match child.read!(Duration.seconds(10))? {
				Stdout(bytes) => bytes
				Stderr(_) => {
					return Err(UnexpectedStderr)
				}
			}
			_ = Fixtures.check(buffer.len() + chunk.len() <= 16_777_220, "bounded frame buffer")?
			receive!(child, buffer.concat(chunk))
		}
		Err(err) => Err(err)
	}

	exchange! : Cmd.Child, U32, Sftp.Request.Body => Try(Sftp.Response.Body, _)
	exchange! = |child, id, body| {
		_ = send!(child, Sftp.Request.encode({ id, body })?)?
		packet = receive!(child, [])?
		reply = Sftp.Response.decode(packet)?
		_ = Fixtures.check(reply.id == id, "response request id")?
		_ = Fixtures.check(Sftp.Response.encode(reply)? == packet, "lossless OpenSSH response")?
		Ok(reply.body)
	}

	ok! : Cmd.Child, U32, Sftp.Request.Body => Try({}, _)
	ok! = |child, id, body| {
		reply = exchange!(child, id, body)?
		match reply {
			Status({ code: 0, .. }) => Ok({})
			_ => Err(UnexpectedReply(Str.inspect(reply)))
		}
	}

	handle! : Cmd.Child, U32, Sftp.Request.Body => Try(List(U8), _)
	handle! = |child, id, body| match exchange!(child, id, body)? {
		Handle(value) => Ok(value)
		other => Err(UnexpectedReply(Str.inspect(other)))
	}

	listing! : Cmd.Child, List(U8), U32, Bool => Try({}, _)
	listing! = |child, handle, id, found| {
		_ = Fixtures.check(id < 80, "READDIR reaches EOF")?
		match exchange!(child, id, Readdir(handle))? {
			Status({ code: 1, .. }) => Fixtures.check(found, "renamed.bin directory entry")
			Names(entries) => {
				_ = Fixtures.check(!entries.is_empty(), "nonempty NAME reply")?
				listing!(child, handle, id + 1, found or entries.any(|entry| entry.filename == Str.to_utf8("renamed.bin")))
			}
			other => Err(UnexpectedReply(Str.inspect(other)))
		}
	}
}
