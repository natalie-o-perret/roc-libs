# sftp

Pure SFTP v3 wire codecs, following [draft-ietf-secsh-filexfer-02](https://www.ietf.org/archive/id/draft-ietf-secsh-filexfer-02.txt).
The authenticated transport and filesystem operations stay with your platform.

```roc
import sftp.Sftp

hello = Sftp.encode(Sftp.init([])?)?
# [0, 0, 0, 5, 1, 0, 0, 0, 3]

match Sftp.decode(buffer) {
    Ok({ packet, rest }) => # process the packet, keep rest for the next one
    Err(Incomplete) => # append more received bytes
    Err(InvalidLength(length)) => # reject the connection
}

version = Sftp.read_version(packet)?
version.version     # require the negotiated version to be 3
version.extensions  # ordered binary (name, data) pairs, including unknown ones

reply = Sftp.status({ id: 7, code: 0, message: "", language: "" })?
status = Sftp.read_status(reply)?
```

The 4-byte length prefix includes the type byte, not the prefix itself.
Frames are bounded to 16 MiB, with invalid lengths rejected before buffering the
body. Unknown packet types remain available as `{ kind, payload }`.
Paths, handles and extension data are binary strings, not lossy UTF-8 text.
Status messages and language tags require valid UTF-8, and unknown status codes
are preserved. Truncated or trailing status fields are rejected.

## File attributes

```roc
attrs = { ..Sftp.Attributes.empty, size: Present(0), permissions: Present(420) }
bytes = Sftp.Attributes.encode(attrs)?
(decoded, rest) = Sftp.Attributes.decode(bytes)?
reply = Sftp.Attributes.packet(7, attrs)?
{ id, attrs: returned } = Sftp.Attributes.read_packet(reply)?
```

`size`, `owner` (`uid`, `gid`), `permissions`, `times` (`atime`, `mtime`) and
`extended` use `Absent` / `Present(value)`, so zero is never confused with an
unspecified field. Both timestamps share flag `0x08`, with access time first.
Times are unsigned seconds since the Unix epoch. Unknown flag bits are rejected.
Binary extension pairs and the presence of an empty extension list are retained.

## Interoperability test

```sh
python3 protocols/sftp/tests/interop.py /path/to/sftp-server
```

Run from the repository root with Roc and an OpenSSH `sftp-server` installed.
It exchanges packets with a local subprocess over pipes, without a network
connection. CI runs the same test against Ubuntu's OpenSSH subsystem.
