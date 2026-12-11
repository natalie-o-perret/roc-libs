"""Check SFTP bytes against struct and a local OpenSSH subsystem over pipes."""

import json
import os
from pathlib import Path
import random
import select
import struct
import subprocess
import sys
import tempfile


def frame(kind, payload):
    return struct.pack(">IB", len(payload) + 1, kind) + payload


def exact(pipe, count):
    result = b""
    while len(result) < count:
        assert select.select([pipe], [], [], 10)[0], "SFTP reply timed out"
        chunk = os.read(pipe.fileno(), count - len(result))
        assert chunk, "SFTP server closed its output"
        result += chunk
    return result


def receive(server):
    prefix = exact(server.stdout, 4)
    length = struct.unpack(">I", prefix)[0]
    assert 0 < length <= 16_777_216, length
    return prefix + exact(server.stdout, length)


def main(server_path):
    source = Path(__file__).with_name("codec.roc")
    with tempfile.TemporaryDirectory(prefix="roc-sftp-") as temporary:
        codec = Path(temporary) / "codec"
        subprocess.run(["roc", "build", str(source), "--opt=speed", f"--output={codec}"], check=True)

        def check(data):
            result = subprocess.run([str(codec)], input=data, capture_output=True, check=True, timeout=10)
            actual = bytes(json.loads(result.stdout))
            assert actual == data, (data, actual)
            return actual

        rng = random.Random(3)
        for _ in range(100):
            check(frame(250, rng.randbytes(rng.randrange(4096))))

        for flags in [bits | extra for bits in range(16) for extra in (0, 0x80000000)]:
            payload = struct.pack(">II", 7, flags)
            if flags & 1:
                payload += struct.pack(">Q", rng.getrandbits(64))
            if flags & 2:
                payload += struct.pack(">II", rng.getrandbits(32), rng.getrandbits(32))
            if flags & 4:
                payload += struct.pack(">I", rng.getrandbits(32))
            if flags & 8:
                payload += struct.pack(">II", rng.getrandbits(32), rng.getrandbits(32))
            if flags & 0x80000000:
                pairs = [(rng.randbytes(3), rng.randbytes(5)) for _ in range(rng.randrange(3))]
                payload += struct.pack(">I", len(pairs))
                for name, value in pairs:
                    payload += struct.pack(">I", len(name)) + name + struct.pack(">I", len(value)) + value
            check(frame(105, payload))

        server = subprocess.Popen([server_path, "-d", temporary], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            server.stdin.write(check(frame(1, struct.pack(">I", 3))))
            server.stdin.flush()
            version = check(receive(server))
            assert version[4] == 2 and struct.unpack(">I", version[5:9])[0] == 3

            path = temporary.encode()
            server.stdin.write(check(frame(17, struct.pack(">II", 43, len(path)) + path)))
            server.stdin.flush()
            attrs = check(receive(server))
            assert attrs[4] == 105 and struct.unpack(">I", attrs[5:9])[0] == 43

            name = b"unsupported@roc-libs.test"
            server.stdin.write(check(frame(200, struct.pack(">II", 42, len(name)) + name)))
            server.stdin.flush()
            status = check(receive(server))
            assert status[4] == 101 and struct.unpack(">II", status[5:13]) == (42, 8)
        finally:
            server.stdin.close()
            try:
                server.wait(timeout=10)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait()
            server.stdout.close()
            server.stderr.close()
        assert server.returncode == 0, server.returncode
    print("100 frames and 32 attribute records matched struct, OpenSSH VERSION, ATTRS and STATUS round-trips passed over local pipes")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: python3 interop.py /path/to/sftp-server")
    main(sys.argv[1])
