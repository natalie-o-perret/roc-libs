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


def string(data):
    return struct.pack(">I", len(data)) + data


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

            def exchange(kind, request_id, payload):
                server.stdin.write(check(frame(kind, struct.pack(">I", request_id) + payload)))
                server.stdin.flush()
                reply = check(receive(server))
                assert struct.unpack(">I", reply[5:9])[0] == request_id, reply
                return reply

            def ok(kind, request_id, payload):
                reply = exchange(kind, request_id, payload)
                assert reply[4] == 101 and struct.unpack(">I", reply[9:13])[0] == 0, reply

            source_path = str(Path(temporary) / "source.bin").encode()
            target_path = str(Path(temporary) / "renamed.bin").encode()
            opened = exchange(3, 44, string(source_path) + struct.pack(">II", 27, 0))
            assert opened[4] == 102, opened
            handle_size = struct.unpack(">I", opened[9:13])[0]
            handle = opened[13:]
            assert len(handle) == handle_size <= 256, opened

            data = bytes(range(256)) * 2
            ok(6, 45, string(handle) + struct.pack(">Q", 0) + string(data))
            content = exchange(5, 46, string(handle) + struct.pack(">QI", 0, len(data)))
            assert content[4] == 103 and content[9:] == string(data), content
            before = exchange(8, 47, string(handle))
            assert before[4] == 105 and struct.unpack(">I", before[9:13])[0] & 1
            assert struct.unpack(">Q", before[13:21])[0] == len(data), before
            ok(10, 48, string(handle) + struct.pack(">IQ", 1, 0))
            after = exchange(8, 49, string(handle))
            assert after[4] == 105 and struct.unpack(">Q", after[13:21])[0] == 0, after
            ok(4, 50, string(handle))
            ok(18, 51, string(source_path) + string(target_path))
            ok(13, 52, string(target_path))
            folder = str(Path(temporary) / "folder").encode()
            ok(14, 53, string(folder) + struct.pack(">I", 0))
            ok(15, 54, string(folder))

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
    print("100 frames and 32 attribute records matched struct, OpenSSH file create/write/read/truncate/rename/remove and mkdir/rmdir passed over local pipes")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: python3 interop.py /path/to/sftp-server")
    main(sys.argv[1])
