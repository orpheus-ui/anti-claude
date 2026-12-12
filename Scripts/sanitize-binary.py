#!/usr/bin/env python3
"""Strip local build metadata from a distributable Mach-O executable."""
import re
import subprocess
import sys
from pathlib import Path

binary = Path(sys.argv[1])
subprocess.run(["strip", "-S", "-x", str(binary)], check=True)
commands = subprocess.check_output(["otool", "-l", str(binary)], text=True)
for path in re.findall(r"cmd LC_RPATH\s+cmdsize \d+\s+path (.*?) \(offset", commands):
    if path.startswith(str(Path.home())) or "/.build/" in path or "/build/" in path or "/Library/Developer/" in path or ".xctoolchain/" in path:
        subprocess.run(["install_name_tool", "-delete_rpath", path, str(binary)], check=True, capture_output=True)
dependencies = subprocess.check_output(["otool", "-L", str(binary)], text=True).splitlines()[1:]
for line in dependencies:
    path = line.strip().split(" (", 1)[0]
    if not path.startswith(("/System/", "/usr/lib/", "@rpath/", "@executable_path/")):
        raise SystemExit("Release executable contains a nonportable dependency.")
print("Executable stripped; local runtime search paths removed.")
