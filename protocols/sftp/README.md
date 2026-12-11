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
Only the stream decoder's `Incomplete` asks for more bytes. An incomplete typed
packet is malformed, not a reason to append bytes from the next frame.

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

## Requests

```roc
request = { id: 7, body: Open({ path: Str.to_utf8("notes.txt"), flags: 1, attrs: Sftp.Attributes.empty }) }
packet = Sftp.Request.encode(request)?
same = Sftp.Request.decode(packet)?
```

Typed bodies cover open, close, read, write, stat/lstat/fstat, setstat/fsetstat,
opendir/readdir, mkdir/rmdir, remove, realpath, rename, readlink and vendor
extensions. Paths, handles and extension payloads stay binary.
OPEN flags use the v3 bitmask. Unknown bits fail, and truncate/exclusive modes
require the create flag. Handles are capped at 256 bytes. READ sizes cannot
exceed `16 MiB - 9`, the largest DATA reply this codec can frame.

The caller owns request-id uniqueness, pending requests, access controls and
handle lifetime. Replies may arrive out of order. Symbolic-link creation is not
yet typed. Unknown wire packets remain available through `Sftp.decode`.

## Responses

```roc
reply = Sftp.Response.decode(packet)?
match reply.body {
    Handle(handle) => # opaque file/directory handle
    Data(bytes) => # a binary READ result
    Names(entries) => # filename, longname and attrs for each entry
    Attrs(attrs) => # STAT / LSTAT / FSTAT result
    Status(status) => # code 0 is success, code 1 is EOF
    ExtendedReply(bytes) => # vendor-specific payload
}
```

`Sftp.Response.encode` writes the same typed replies. NAME replies retain their
entry count, binary filenames and longnames, and each entry's attributes.
Declared counts are checked against the available bytes, and trailing data fails.
The caller matches `reply.id` against pending requests, bounds DATA to the
requested read length, and continues READDIR until an EOF status is received.

## Interoperability test

```sh
roc test protocols/sftp/tests/interop.roc
roc protocols/sftp/tests/interop.roc -- /path/to/sftp-server
```

Run from the repository root with Roc and an OpenSSH `sftp-server` installed.
It exchanges packets with a local subprocess over pipes, without a network
connection. File operations stay inside a disposable temporary directory.
CI runs the same test against Ubuntu's OpenSSH subsystem.
The harness is Roc too, with independent byte fixtures for 100 binary frames
and all 32 attribute flag combinations. Child I/O has 10-second timeouts and
a 30-second process deadline. The child and temporary directory are cleaned up
on both success and failure. OpenSSH is the only external test peer.
