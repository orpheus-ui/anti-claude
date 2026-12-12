#!/usr/bin/env python3
"""Exercise framing and fail-closed behavior of the unbundled compiled helper."""
import json
import struct
import subprocess
import sys
from pathlib import Path

helper = Path(sys.argv[1]) / "GuardBridge"

def exchange(payload):
    process = subprocess.run([str(helper)], input=payload, capture_output=True, timeout=4)
    assert process.returncode == 0, process.stderr.decode(errors="replace")
    assert len(process.stdout) >= 4
    size, = struct.unpack("<I", process.stdout[:4])
    assert size == len(process.stdout) - 4
    response = json.loads(process.stdout[4:])
    assert response["protocolVersion"] == 1
    assert response["allowed"] is False
    return response

def frame(data):
    return struct.pack("<I", len(data)) + data

assert exchange(frame(b'{"command":"status"}'))["reason"] == "setup"
assert exchange(frame(b'{"command":"disable"}'))["reason"] == "invalid-request"
assert exchange(frame(b'not json'))["reason"] == "invalid-request"
assert exchange(struct.pack("<I", 65_537))["reason"] == "invalid-request"
assert exchange(struct.pack("<I", 20) + b"short")["reason"] == "invalid-request"
short = subprocess.run([str(helper)], input=b"\x01", capture_output=True, timeout=4)
assert short.returncode == 1 and not short.stdout
print("Native bridge: 6 framing/setup/fail-closed checks passed.")
